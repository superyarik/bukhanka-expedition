extends "res://tests/van_model.gd"
## The game on the body that art/tools/build_van.py makes: everything that the code hangs on it or moves through it
## is where the model has its place for it. tests/van_model.gd checks the models alone.
const EightArt = preload("res://eight_by_eight_art.gd")
const Sharks = preload("res://bus_sharks.gd")
const Routes = preload("res://bus_routes.gd")
const Variants = preload("res://van_variants.gd")
const GraphicsLighting = preload("res://graphics_lighting.gd")
const LampHalos = preload("res://lamp_halos.gd")
const LAMPS := {"head":"vanlamp_head","tail":"vanlamp_tail","stop":"vanlamp_stop","reverse":"vanlamp_reverse","corner_l":"vanlamp_corner_l",
    "corner_r":"vanlamp_corner_r","blinker_l":"vanlamp_blinker_l","blinker_r":"vanlamp_blinker_r"}
const DT := 1.0/120.0
const CLEAR := 0.10 # m before a cabin camera: at the widest zoom the corner of its near plane is 0.08 m away
const DOORWAY := Rect2(-0.273,0.163,0.942,1.382) # z and y of the opening in the right side
const FORMER_FILES := ["bukhanka_body","bukhanka_taxi_door","bukhanka_stock_wipers"]
var game: Node3D
var body: Node3D
var skin: Dictionary # the surfaces of the body model in the frame of the body, see surfaces()

func _run() -> void:
    former_files_gone()
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    for i in 20:
        await physics_frame
    body = game.body_art
    skin = surfaces(game.BODY_PATH)
    lamps_on_the_glass()
    halos_on_the_lamps()
    door_on_its_hinge()
    await taxi_way()
    bus_way()
    wipers_sweep()
    await cabin_cameras()
    cabin_light_is_soft()
    mint_meets()
    kit_on_the_body()
    cabin_keeps_its_colours()
    print("VAN_FIT failures=",failures)
    quit(int(failures != 0))

## What is drawn under a node, by material or, for a material without a name, by the node: as surfaces(), in the
## frame of the body.
func drawn(top: Node3D) -> Dictionary:
    var found := {}
    for part: MeshInstance3D in top.find_children("*","MeshInstance3D",true,false):
        if not part.is_visible_in_tree() or part.mesh == null:
            continue
        var to_body := body.global_transform.affine_inverse()*part.global_transform
        for i in part.mesh.get_surface_count():
            var coat := part.get_active_material(i) as StandardMaterial3D
            var label: String = coat.resource_name if coat != null and coat.resource_name != "" else String(part.name)
            var faces := corners_of(part.mesh,i)
            if not found.has(label):
                found[label] = {"corners":PackedVector3Array(),"one_sided":coat != null and coat.cull_mode == BaseMaterial3D.CULL_BACK}
            found[label].corners.append_array(to_body*faces)
    for label: String in found:
        found[label]["rays"] = TriangleMesh.new()
        found[label].rays.create_from_faces(found[label].corners)
        if found[label].one_sided:
            found[label].twins = twins(found[label].corners)
    return found

func corners_of(mesh: Mesh, surface: int) -> PackedVector3Array:
    var arrays := mesh.surface_get_arrays(surface)
    if arrays[Mesh.ARRAY_INDEX] == null:
        return arrays[Mesh.ARRAY_VERTEX]
    return PackedVector3Array(Array(arrays[Mesh.ARRAY_INDEX]).map(func(k: int) -> Vector3: return arrays[Mesh.ARRAY_VERTEX][k]))

## How far a point is from the nearest triangle.
func distance(p: Vector3, corners: PackedVector3Array) -> float:
    var near := INF
    for i in range(0,corners.size(),3):
        var a := corners[i]
        var b := corners[i+1]
        var c := corners[i+2]
        var flat := Plane(a,b,c).project(p)
        var share := Geometry3D.get_triangle_barycentric_coords(flat,a,b,c)
        if minf(share.x,minf(share.y,share.z)) >= 0.0:
            near = minf(near,p.distance_to(flat))
        for side: Array in [[a,b],[b,c],[c,a]]:
            near = minf(near,p.distance_to(Geometry3D.get_closest_point_to_segment(p,side[0],side[1])))
    return near

func of_side(corners: PackedVector3Array, side: float) -> PackedVector3Array:
    var kept := PackedVector3Array()
    for i in range(0,corners.size(),3):
        if side == 0.0 or (corners[i].x+corners[i+1].x+corners[i+2].x)*side > 0.0:
            kept.append_array(corners.slice(i,i+3))
    return kept

func former_files_gone() -> void:
    var left := FORMER_FILES.filter(func(file: String) -> bool: return FileAccess.file_exists("res://art/%s.glb" % file) or ResourceLoader.exists("res://art/%s.glb" % file))
    check(left.is_empty(),"former_files_gone: none of the former models is imported: %s" % [left])
    check(FileAccess.file_exists("res://art/tools/old_van/.gdignore"),"former_files_gone: their folder is out of the import and of every package")
    var users := []
    for file: String in DirAccess.get_files_at("res://"):
        if file.get_extension() in ["gd","tscn","cfg"]:
            var text := FileAccess.get_file_as_string("res://"+file)
            users.append_array(FORMER_FILES.filter(func(name: String) -> bool: return text.contains("art/"+name)).map(func(name: String) -> String: return file+": "+name))
    check(users.is_empty(),"former_files_gone: the game names none of them: %s" % [users])

func lamps_on_the_glass() -> void:
    var lamps: Node3D = game.lamps
    var all := drawn(body)
    for id: String in LAMPS:
        var glass: PackedVector3Array = skin[LAMPS[id]].corners
        # The lamp burns in the glass of the model and in nothing else.
        var burning := []
        for part: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
            for i in part.mesh.get_surface_count():
                if part.get_active_material(i) in lamps.groups.get(id,[]):
                    burning.append(part.get_active_material(i).resource_name)
        check(burning == [LAMPS[id]] and lamps.groups[id].size() == 1,"lamps_on_the_glass: %s burns in %s" % [id,burning])
        # Nothing that the code made lies over it: what one sees of the middle of every pane is that pane.
        var hidden := {}
        var panes := 0
        for i in range(0,glass.size(),3):
            var middle := (glass[i]+glass[i+1]+glass[i+2])/3.0
            var way := Vector3(signf(middle.x),0,0) if absf(middle.x) > 0.8 and absf(middle.z) < 1.0 else Vector3(0,0,signf(middle.z))
            if absf((glass[i+1]-glass[i]).cross(glass[i+2]-glass[i]).normalized().dot(way)) < 0.5:
                continue # the edge of a lens, it may stand in its frame
            panes += 1
            var seen := meets([all],middle+way*0.5,-way)
            if not seen.get("name","nothing").begins_with("vanlamp_"):
                hidden[seen.get("name","nothing")] = true
        check(panes > 0 and hidden.is_empty(),"lamps_on_the_glass: nothing lies over the %d panes of %s: %s" % [panes,id,hidden.keys()])
    for i in 2:
        var at: Vector3 = lamps.beams[i].position
        var near := distance(at,of_side(skin["vanlamp_head"].corners,-1.0 if i == 0 else 1.0))
        check(near < 0.02 and at.z < -2.068 and at.y > 0.5,"lamps_on_the_glass: a beam starts %.0f mm before the %s headlamp" % [near*1000.0,["left","right"][i]])
    var m := EightArt.lamp_mounts(-1)
    for i in 2:
        check(distance(m.tail[i],of_side(skin["vanlamp_tail"].corners,-1.0 if i == 0 else 1.0)) < 0.02,"lamps_on_the_glass: the point of the %s tail lamp is on it" % ["left","right"][i])
    var tail := box_of(skin["vanlamp_tail"].corners)
    var pool: Vector3 = lamps.tail_pool.position
    check(pool.y > tail.position.y and pool.y < tail.end.y and pool.z >= tail.end.z and pool.z < tail.end.z+0.02,"lamps_on_the_glass: the red pool starts at the height of the tail lamps and just behind them: %.3v" % pool)
    var back := distance(lamps.reverse_pool.position,skin["vanlamp_reverse"].corners)
    check(back < 0.02 and lamps.reverse_pool.position.z > box_of(skin["vanlamp_reverse"].corners).end.z,"lamps_on_the_glass: the reversing light starts %.0f mm behind its lamp" % (back*1000.0))
    # The flutes: a picture from edge to edge on each lens, in a material that no 8x8 lacks.
    var mesh: MeshInstance3D = body.find_children("VanBody*","MeshInstance3D",true,false)[0] if not body is MeshInstance3D else body
    for i in mesh.mesh.get_surface_count():
        if mesh.mesh.surface_get_material(i).resource_name != "vanlamp_head":
            continue
        var lens := mesh.get_active_material(i) as StandardMaterial3D
        var other := Node3D.new()
        var disc := EightArt.add_lenses(other,0)[0][0] as StandardMaterial3D
        other.free()
        check(lens.emission_texture == EightArt.fluting(Color("#fff9e8")) and ShaderWarmup._shader_of(lens) == ShaderWarmup._shader_of(disc),"lamps_on_the_glass: the headlamp glows through its flutes, with the shader of the 8x8")
        var arrays := mesh.mesh.surface_get_arrays(i)
        var worst := 0.0
        for k in arrays[Mesh.ARRAY_VERTEX].size():
            var p: Vector3 = arrays[Mesh.ARRAY_VERTEX][k]
            if p.y > 0.5:
                var place := Vector2(p.x-0.596*signf(p.x),p.y-0.676)/0.19+Vector2(0.5,0.5)
                worst = maxf(worst,place.distance_to(arrays[Mesh.ARRAY_TEX_UV][k]))
        check(worst < 0.01,"lamps_on_the_glass: the picture is centred on each lens, off by %.3f at most" % worst)

func halos_on_the_lamps() -> void:
    var halos := LampHalos.new()
    game.add_child(halos)
    halos.setup(game.lamps,body,[],{})
    for want: Array in [["head",[-1.0,1.0]],["tail",[-1.0,1.0]],["stop",[-1.0,0.0,1.0]],["reverse",[-1.0]]]:
        var places: Array = halos.places(body,want[0])
        places.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x)
        var sides := places.map(func(p: Vector3) -> float: return 0.0 if absf(p.x) < 0.05 else signf(p.x))
        var far: Array = places.map(func(p: Vector3) -> float: return distance(p,skin[LAMPS[want[0]]].corners))
        check(sides == want[1] and far.max() < 0.02,"halos_on_the_lamps: %s: a halo on each lamp: %s, %.0f mm from the glass" % [want[0],places,far.max()*1000.0 if not far.is_empty() else -1.0])
    halos.queue_free()

func door_on_its_hinge() -> void:
    var taxi: Node3D = game.taxi
    var shut := surfaces(taxi.DOOR)
    check(taxi.hinge.position.is_equal_approx(HINGE) and taxi.door_art.position.is_equal_approx(-HINGE),"door_on_its_hinge: the door turns round the line of its hinges: %.3v" % taxi.hinge.position)
    check(is_equal_approx(taxi.OPEN_ANGLE,OPEN) and is_equal_approx(game.bus.OPEN_ANGLE,OPEN),"door_on_its_hinge: taxi and bus open it equally wide")
    # Shut, its edges stand in the seam: that is for seams_closed of tests/van_model.gd. On its first half the upper
    # front corner turns out from under the gutter, and the lower one over the end of the sill: nobody sees that.
    for step in range(1,11):
        taxi.hinge.rotation.y = taxi.OPEN_ANGLE*step/10.0
        var through := {}
        var found := crossings(drawn(taxi.hinge)["olive"].corners,[skin],["cabin"])
        for name: String in found:
            for at: Vector3 in found[name]:
                if step > 5 or not (at.y > 1.46 or at.distance_to(Vector3(0.89,0.20,HINGE.z)) < 0.06):
                    through[name] = at
        check(through.is_empty(),"door_on_its_hinge: at %.2f rad the door goes through nothing of the body: %s" % [taxi.hinge.rotation.y,through])
    taxi.hinge.rotation.y = 0.0
    var back := drawn(taxi.hinge)["olive"].corners as PackedVector3Array
    check(box_of(back).is_equal_approx(box_of(shut["olive"].corners)),"door_on_its_hinge: shut, it stands in its opening")

## Where the edges of some triangles go through the surfaces of the models, by surface.
func crossings(corners: PackedVector3Array, models: Array, skip := []) -> Dictionary:
    var found := {}
    for i in range(0,corners.size(),3):
        for k in 3:
            var a := corners[i+k]
            var b := corners[i+(k+1)%3]
            if a.distance_to(b) < 0.0001:
                continue
            for model: Dictionary in models:
                for name: String in model:
                    if name in skip:
                        continue
                    var hit: Dictionary = model[name].rays.intersect_segment(a,b)
                    if not hit.is_empty():
                        found[name] = found.get(name,[])+[hit.position]
    return found

## The corners of a shark in the frame of the body.
func shark_corners(shark: Node3D) -> PackedVector3Array:
    var all := PackedVector3Array()
    for part: MeshInstance3D in shark.find_children("*","MeshInstance3D",true,false):
        for i in part.mesh.get_surface_count():
            all.append_array(body.global_transform.affine_inverse()*part.global_transform*corners_of(part.mesh,i))
    return all

## One moment of a shark on its way: what it goes through, how far it is out of the doorway, how far over the ceiling.
func passes(shark: Node3D, door: Dictionary, seen: Dictionary) -> void:
    var corners := shark_corners(shark)
    var found := crossings(corners,[skin,door],["cabin","Clear glazing","steel","bumper","underside"])
    for name: String in found:
        seen.through[name] = found[name][0]
    for p in corners:
        if absf(p.x-0.90) < 0.05: # in the plane of the side
            var out := maxf(maxf(DOORWAY.position.x-p.z,p.z-DOORWAY.end.x),maxf(DOORWAY.position.y-p.y,p.y-DOORWAY.end.y))
            if out > seen.out:
                seen.out = out
                seen.worst = p
            seen.doorway += 1
        elif p.x < 0.78 and p.y > 1.3:
            var over := meets([skin],p,Vector3.UP)
            if over.get("name","nothing") != "cabin":
                seen.above[over.get("name","nothing")] = true
            else:
                seen.room = minf(seen.room,over.far)

func fresh_look() -> Dictionary:
    return {"through":{},"out":-INF,"worst":Vector3.ZERO,"doorway":0,"above":{},"room":INF}

func told(seen: Dictionary, label: String) -> void:
    check(seen.doorway > 50 and seen.out < 0.0,"%s goes through the doorway, %.0f mm from its edge at the nearest, %.2v" % [label,-seen.out*1000.0,seen.worst])
    check(seen.through.is_empty(),"%s goes through no panel and not through the open door: %s" % [label,seen.through])
    check(seen.above.is_empty(),"%s stays under the ceiling, %.0f mm at the nearest %s" % [label,seen.room*1000.0,seen.above.keys()])

func taxi_way() -> void:
    var taxi: Node3D = game.taxi
    game.car.freeze = true
    var stop: Dictionary = taxi.stops[0]
    game.car.global_transform = Transform3D(Basis(Vector3.UP,float(stop.yaw)),Vector3(stop.park.x,game.course.sample(stop.park.x,stop.park.y)+0.41,stop.park.y))
    game.car.linear_velocity = Vector3.ZERO
    for i in 3:
        await physics_frame
    taxi.set_enabled(true)
    for way: String in ["in","out"]:
        taxi.state = taxi.BOARDING if way == "in" else taxi.ALIGHTING
        taxi.pickup_index = 0
        taxi.target_index = -1 if way == "in" else 0
        taxi.elapsed = 0.0
        if way == "in":
            taxi.waiting[0].hide()
            taxi.passenger = taxi._shark(0)
            taxi.world.add_child(taxi.passenger)
            taxi.passenger.global_position = taxi.waiting[0].global_position
        var seen := fresh_look()
        for i in int(taxi.SERVICE_TIME/DT)-2:
            taxi.step(DT,true)
            if i%8 == 0:
                passes(taxi.passenger,drawn(taxi.hinge),seen)
        told(seen,"taxi_way: the passenger on its way "+way)
        for i in 4:
            taxi.step(DT,true)
    taxi.set_enabled(false)

func bus_way() -> void:
    var taxi: Node3D = game.taxi
    var pool := Sharks.new()
    game.add_child(pool)
    pool.setup(body)
    var stop := {"park":Vector2(body.global_position.x,body.global_position.z),"yaw":body.global_rotation.y}
    var ground: Callable = func(at: Vector2) -> Vector3: return Vector3(at.x,game.course.sample(at.x,at.y),at.y)
    taxi.hinge.rotation.y = taxi.OPEN_ANGLE
    var door := drawn(taxi.hinge)
    var seats: Array = range(Routes.SEATS.size())
    for seat: int in seats:
        pool.show_queue([{"to":1,"size":0.70,"color":2}],[ground.call(Routes.queue_point(stop,0))],stop.yaw) # the largest one
        pool.board(0,seat)
        var shark: Node3D = pool.sharks.filter(func(one: Node3D) -> bool: return one.state == Sharks.State.BOARDING)[0]
        for way: String in ["in","out"]:
            var seen := fresh_look()
            if way == "out":
                pool.alight(seat,ground.call(Sharks.exit_point(stop,0)))
            for i in int(Sharks.TRIP/DT)+2:
                pool.step(DT,game.car)
                if i%8 == 0:
                    passes(shark,door,seen)
            told(seen,"bus_way: the shark of seat %d on its way %s" % [seat,way])
            if way == "in":
                var sits := fresh_look()
                for i in 360: # at every phase of the sway
                    if i%31 == 0:
                        pool.bump()
                    pool.step(DT,game.car)
                    if i%10 == 0:
                        passes(shark,{},sits)
                check(sits.above.is_empty() and sits.through.is_empty() and box_of(shark_corners(shark)).end.x < 0.80,"bus_way: on seat %d it is inside, its head %s under the ceiling also on a bump" % [seat,"far" if sits.room == INF else "%.0f mm" % (sits.room*1000.0)])
        pool.clear_riders()
    taxi.hinge.rotation.y = 0.0
    pool.queue_free()

## The blades lie on the glass from one end of the sweep to the other, and the arms turn on the cowl under it.
func wipers_sweep() -> void:
    var winter: Node3D = game.winter
    check(winter.wiper_rigs.size() == 2 and winter.wiper_rigs.all(func(rig: Node3D) -> bool: return body.is_ancestor_of(rig)),"wipers_sweep: the blizzard moves the pair of the van")
    for step in 5:
        winter.sweep = step/4.0
        winter._draw_wipers()
        for rig: Node3D in winter.wiper_rigs:
            var near := INF
            var far := 0.0
            var beside := 0
            for p in drawn(rig)["rubber"].corners as PackedVector3Array:
                var out := p.distance_to(body.to_local(rig.global_position))
                if out < 0.12:
                    continue
                var hit := meets([{"glass":skin["Clear glazing"]}],p+Vector3(0,0,-0.3),Vector3.BACK)
                if hit.is_empty() or hit.at.z > 0.0:
                    beside += 1
                    continue
                near = minf(near,hit.at.z-p.z)
                far = maxf(far,hit.at.z-p.z)
            check(beside == 0 and near > 0.0 and near < 0.02 and far < 0.075,"wipers_sweep: %s at %.2f: from %.0f to %.0f mm before the glass, %d points beside it" % [rig.name,winter.sweep,near*1000.0,far*1000.0,beside])
    winter.sweep = 0.0
    winter._draw_wipers()
    for rig: Node3D in winter.wiper_rigs:
        var at := body.to_local(rig.global_position)
        var foot := distance(at,skin["olive"].corners)
        check(foot < 0.03 and absf(absf(at.x)-0.524) < 0.01,"wipers_sweep: %s turns %.0f mm from the cowl" % [rig.name,foot*1000.0])

## Both cabin cameras, wherever the player looks: nothing is so near that the near plane cuts it. The driver has the
## wheel, the gauges and the mirror in the picture, and the road between them.
func cabin_cameras() -> void:
    var all := drawn(body)
    for name: String in ["PlushShark","TaxiShark"]:
        all.erase(name)
    for mode: int in [game.DRIVER_MODE,game.REAR_CABIN_MODE]:
        game.camera_mode = mode
        game.cabin_look = Vector2.ZERO
        for i in 3:
            await process_frame
        var view: Transform3D = body.global_transform.affine_inverse()*game.chase.global_transform
        var label := "driver" if mode == game.DRIVER_MODE else "rear"
        check(game.chase.near <= 0.0351,"cabin_cameras: %s: the near plane is at %.3f m" % [label,game.chase.near])
        var close := {}
        var open := {}
        for yaw in range(-120,121,5): # the look goes 59 degrees aside, the widest picture 60 more
            for pitch in range(-80,71,5):
                var way := view.basis*(Basis.from_euler(Vector3(deg_to_rad(pitch),deg_to_rad(yaw),0))*Vector3.FORWARD)
                var hit := meets([all],view.origin,way)
                if not hit.is_empty() and hit.far < CLEAR:
                    close[hit.name] = minf(close.get(hit.name,INF),hit.far)
                elif hit.is_empty():
                    open["%d,%d" % [yaw,pitch]] = true
        check(close.is_empty(),"cabin_cameras: %s: nothing nearer than 10 cm in any look: %s" % [label,close])
        check(open.is_empty(),"cabin_cameras: %s: the cabin is closed all round, glass or panel in every look: %s" % [label,open.keys()])
    game.camera_mode = game.DRIVER_MODE
    for i in 30:
        await process_frame
    var size: Vector2 = root.get_visible_rect().size
    for part: Array in [["the upper rim of the wheel",Vector3(-0.49,1.099,-1.679),0.60,0.85],["the top of the large gauge",Vector3(-0.555,1.01,-1.598),0.70,0.97]]:
        var at: Vector2 = game.chase.unproject_position(body.to_global(part[1]))/size
        check(at.x > 0.02 and at.x < 0.98 and at.y > part[2] and at.y < part[3],"cabin_cameras: driver: %s is in the picture at %.2v" % [part[0],at])
    var eye: Vector3 = body.to_local(game.chase.global_position)
    # Up a hill one drives by the glass over the horizon: it is what the driver sees of the road there.
    var over := 0
    while over < 30 and meets([all],eye,Basis(Vector3.RIGHT,deg_to_rad(over+1))*Vector3.FORWARD).get("name","") == "Clear glazing":
        over += 1
    check(over >= 12,"cabin_cameras: driver: straight ahead the glass reaches %d degrees over the horizon" % over)
    var hidden := []
    for yaw in range(-36,25,4):
        for pitch in range(-20,13,2):
            var hit := meets([all],eye,Basis.from_euler(Vector3(deg_to_rad(pitch),deg_to_rad(yaw),0))*Vector3.FORWARD)
            if hit.is_empty() or hit.name != "Clear glazing":
                hidden.append("%d,%d %s" % [yaw,pitch,hit.get("name","nothing")])
    check(hidden.is_empty(),"cabin_cameras: driver: the road is free: %s" % [hidden])
    var own := []
    for yaw in range(-40,41,8): # the whole picture when the driver looks straight down
        for pitch in range(-78,-14,4):
            var hit := meets([all],eye,Basis.from_euler(Vector3(deg_to_rad(pitch),deg_to_rad(yaw),0))*Vector3.FORWARD)
            if not hit.is_empty() and hit.at.y > 1.2 and hit.at.z > eye.z-0.25:
                own.append("%d,%d %.2v" % [yaw,pitch,hit.at])
    check(own.is_empty(),"cabin_cameras: driver: the back of the own seat is not in the picture: %s" % [own])
    game.camera_mode = 0

## The light of the cabin has no shadow, so it reaches through the roof: it burns no spot into the ceiling, and none
## into the ribs of the roof and the gutter, whose sides look at a light under them. A highlight of it on the paint
## would be a white dash in the night, however weak the light is: it makes none.
func cabin_light_is_soft() -> void:
    var light := body.find_child("CabinBounce",true,false) as OmniLight3D
    var at := body.to_local(light.global_position)
    var looks := {"ceiling":["cabin",[]],"roof":["olive",[]],"gutter":["olive",[]]} # surface, rays
    for z in range(-120,161):
        for x in range(-28,29,2):
            looks.ceiling[1].append([Vector3(x*0.025,1.2,z*0.01),Vector3.UP])
            looks.roof[1].append([Vector3(x*0.025,2.0,z*0.01),Vector3.DOWN])
        for side: float in [-1.0,1.0]:
            for x: float in [0.80,0.82,0.83,0.835,0.84,0.845,0.85]:
                looks.gutter[1].append([Vector3(side*x,2.0,z*0.01),Vector3.DOWN])
            for y: float in [1.50,1.515,1.53,1.535,1.54,1.545,1.55,1.56,1.58]: # level and from below
                looks.gutter[1].append([Vector3(side*1.5,y,z*0.01),Vector3(-side,0,0)])
                looks.gutter[1].append([Vector3(side*1.5,y-0.5,z*0.01),Vector3(-side*0.66,0.5,0)])
    var brightest := {}
    var where := {}
    for name: String in looks:
        var met := 0
        brightest[name] = 0.0
        for ray: Array in looks[name][1]:
            var hit := meets([{"it":skin[looks[name][0]]}],ray[0],ray[1])
            if hit.is_empty() or hit.at.y < 1.5:
                continue
            met += 1
            var gap: Vector3 = at-hit.at
            var reach := pow(maxf(1.0-pow(gap.length()/light.omni_range,4.0),0.0),2.0)*pow(gap.length(),-light.omni_attenuation)
            var facing := shading(skin[looks[name][0]],hit.at-ray[1].normalized()*0.01,ray[1].normalized()*0.02)
            var lit := light.light_energy*reach*maxf(facing.dot(gap.normalized()),0.0)
            if lit > brightest[name]:
                brightest[name] = lit
                where[name] = hit.at
        check(met*3 > looks[name][1].size(),"cabin_light_is_soft: %s: %d of %d looks meet it" % [name,met,looks[name][1].size()])
    check(brightest.ceiling < 0.6 and brightest.roof < 0.03 and brightest.gutter < 0.10,"cabin_light_is_soft: at most %.2f on the ceiling, %.3f on the roof and %.3f on the gutter: %s" % [brightest.ceiling,brightest.roof,brightest.gutter,where])
    check(light.light_specular == 0.0,"cabin_light_is_soft: it makes no highlight: %.2f" % light.light_specular)

## The two colours of Mint are a picture over the height: body and door show the same one at the same height.
func mint_meets() -> void:
    Variants.decorate(body,game.garage.wheels,game.taxi.door_art,3)
    var change := []
    for top: Node3D in [body,game.taxi.door_art]:
        var green := -INF
        var white := INF
        var off := 0.0
        for part: MeshInstance3D in top.find_children("Van*","MeshInstance3D",true,false)+([top] if top is MeshInstance3D else []):
            for i in part.mesh.get_surface_count():
                var coat := part.get_active_material(i) as StandardMaterial3D
                if coat == null or not coat.resource_name in Variants.PAINT:
                    continue
                var picture := coat.albedo_texture.get_image()
                var arrays := part.mesh.surface_get_arrays(i)
                for k in arrays[Mesh.ARRAY_VERTEX].size():
                    var high: float = (body.global_transform.affine_inverse()*part.global_transform*arrays[Mesh.ARRAY_VERTEX][k]).y
                    var place: Vector2 = arrays[Mesh.ARRAY_TEX_UV][k]
                    off = maxf(off,absf(place.y-clampf(high*0.5,0.005,0.995)))
                    if picture.get_pixel(0,int(place.y*picture.get_height())).is_equal_approx(picture.get_pixel(0,0)):
                        green = maxf(green,high)
                    else:
                        white = minf(white,high)
        change.append([green,white])
        check(off < 0.002 and green < white and green > 0.5 and white < 1.3,"mint_meets: %s: green up to %.3f m, white from %.3f m" % [top.name,green,white])
    check(maxf(change[0][0],change[1][0]) < minf(change[0][1],change[1][1]),"mint_meets: one height for the body and for the door")
    Variants.decorate(body,game.garage.wheels,game.taxi.door_art,0)
    var gone := Variants.PAINT.filter(func(name: String) -> bool: return not skin.has(name))+VanGrime.Paint.filter(func(name: String) -> bool: return not skin.has(name))
    check(gone.is_empty(),"mint_meets: paint and mud ask for no surface that is not there: %s" % [gone])

## The kit of the orange van, in every pose: the rack stands on the roof with its feet, the undertray and the beam of
## the spare wheel reach to the bumpers and stand out of them, and the kit is before no more than a third of a lamp
## for the camera behind or the road ahead.
func kit_on_the_body() -> void:
    var gear := Variants.decorate(body,game.garage.wheels,game.taxi.door_art,2)
    var to_body := body.global_transform.affine_inverse()
    for pose: Array in [["on the ground",0.0,0.0],["in flight",1.0,0.0],["in drift",0.0,1.0]]:
        Variants.transform_gear(gear,pose[1],pose[2])
        var worst := Vector2(INF,-INF)
        var rack := gear.get_node("RoofRack/Mesh") as MeshInstance3D
        var feet := {} # the lowest points of its mesh, by foot
        for i in rack.mesh.get_surface_count():
            for p in points(rack.mesh,i):
                if p.y < -0.03:
                    var key := Vector2(signf(p.x),floorf(p.z/0.8))
                    feet[key] = feet.get(key,AABB(p,Vector3.ZERO)).expand(p)
        check(feet.size() == 8,"kit_on_the_body: the rack has %d feet" % feet.size())
        for foot: AABB in feet.values():
            var least := INF
            for k in 9:
                var p: Vector3 = to_body*rack.global_transform*(foot.position+foot.size*Vector3(0.5*(k%3),0.0,0.5*(k/3)))
                least = minf(least,p.y-float(meets([skin],p+Vector3.UP*0.3,Vector3.DOWN).get("at",Vector3.DOWN).y))
            worst = Vector2(minf(worst.x,least),maxf(worst.y,least))
        check(worst.x > -0.02 and worst.y < 0.002,"kit_on_the_body: %s the feet of the rack stand %.0f to %.0f mm over the roof" % [pose[0],worst.x*1000.0,worst.y*1000.0])
        for end: Array in [["FrontBullbar",-1.0],["RearCarrier",1.0]]:
            var group := gear.get_node(end[0]+"/Mesh") as MeshInstance3D
            var box: AABB = to_body*group.global_transform*box_of(points(group.mesh,0).slice(0,24)) # the beam is the first thing in it
            var gap := -INF
            var out := INF # how far the beam stands out of the van, where that is least
            for x: float in [-0.6,-0.3,0.0,0.3,0.6]:
                var near := INF
                for share: float in [0.1,0.5,0.9]:
                    var wall := meets([skin],Vector3(x,box.position.y+box.size.y*share,3.0*end[1]),Vector3(0,0,-end[1]))
                    near = minf(near,(box.position.z if end[1] > 0.0 else -box.end.z)-float(wall.get("at",Vector3.ZERO).z)*end[1])
                    out = minf(out,box.size.z+near)
                gap = maxf(gap,near)
            check(gap < 0.03 and out > 0.01,"kit_on_the_body: %s the lowest beam of %s begins %.0f mm from the van and its face is at least %.0f mm outside" % [pose[0],end[0],gap*1000.0,out*1000.0])
        var kit := [drawn(gear)]
        var most := [0.0,"none"]
        var lamps := {"fog_rear":[]}
        for id: String in LAMPS:
            lamps[id] = range(0,skin[LAMPS[id]].corners.size(),3).map(func(i: int) -> Vector3: return (skin[LAMPS[id]].corners[i]+skin[LAMPS[id]].corners[i+1]+skin[LAMPS[id]].corners[i+2])/3.0)
        for y: float in [-0.025,0.0,0.025]:
            lamps.fog_rear.append(to_body*game.lamps.fog_rear_lens.global_position+Vector3(0,y,0))
        for id: String in lamps:
            var covered := 0
            var count := 0
            for p: Vector3 in lamps[id]:
                if p.z < 0.0 and pose[2] > 0.0:
                    continue # in drift the undertray clears the splitter and is before the lower edge of the headlamps
                var out := Vector3(0,0.35,1.0) if p.z > 0.0 else Vector3.FORWARD
                count += 1
                covered += int(meets(kit,p+out,-out).get("far",9.0) < out.length()-0.001)
            if float(covered)/count > most[0]:
                most = [float(covered)/count,id]
        check(most[0] < 0.34,"kit_on_the_body: %s the lamp it covers most is %s, by %.0f %%" % [pose[0],most[1],most[0]*100.0])
    Variants.decorate(body,game.garage.wheels,game.taxi.door_art,0)

func cabin_keeps_its_colours() -> void:
    var shown := func() -> Array:
        var flags := []
        for top: Node3D in [body,game.taxi.door_art,game.garage.parked[0],game.mountain_fleet.stock_art]:
            for part: MeshInstance3D in top.find_children("*","MeshInstance3D",true,false):
                for i in part.mesh.get_surface_count():
                    var coat := part.get_active_material(i) as StandardMaterial3D
                    if coat != null and coat.resource_name == "cabin":
                        flags.append(coat.vertex_color_use_as_albedo)
        return flags
    # The materials belong to the files: a fresh instance has those of the van, and none of what the code hangs on it.
    var shade := func(on: bool) -> void:
        for path: String in [game.BODY_PATH,game.taxi.DOOR]:
            var fresh: Node3D = load(path).instantiate()
            GraphicsLighting.shade_van(fresh,on)
            fresh.free()
    for on: bool in [false,true]:
        shade.call(on)
        var flags: Array = shown.call()
        check(flags.size() >= 4 and flags.all(func(flag: bool) -> bool: return flag),"cabin_keeps_its_colours: with the shade %s every cabin shows its colours: %s" % ["on" if on else "off",flags])
