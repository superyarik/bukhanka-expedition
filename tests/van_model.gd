extends SceneTree
## The models that art/tools/build_van.py makes: what they cost, that they fit the van of the game,
## and that nothing in the files names a make or the place they come from.
const AxleArt = preload("res://axle_art.gd")
const ShaderWarmup = preload("res://shader_warmup.gd")
const VanGrime = preload("res://van_grime.gd")
const PropBatch = preload("res://prop_batch.gd")
const WHEEL := "res://art/van_wheel.glb"
const OLD_WHEEL := "res://art/bukhanka_wheel.glb"
const BODY := "res://art/van_body.glb"
const DOOR := "res://art/van_door.glb"
const WIPERS := "res://art/van_wipers.glb"
const PARKED := "res://art/van_parked.glb" # its own test is tests/van_parked.gd
## The former van: the size of its three files, its vertex formats and the colours of its cabin. What it asked of the
## engine, the new one may ask too, see former_shaders().
const FORMER_BYTES := 2259992
const FORMER_FORMATS := [34359742487,34359742495,34896613399,34896613407]
const FORMER_COLOURS := {"dashboard":Color(0.3424,0.3624,0.3542),"seat vinyl":Color(0.4341,0.4114,0.3750),
    "Interior warm gray":Color(0.6180,0.6012,0.5371),"Bench charcoal blue":Color(0.3354,0.3915,0.4128),"Cabin rubber floor":Color(0.2151,0.2321,0.2151)}
const BODY_SURFACES := ["olive","bumper","underside","steel","Clear glazing","cabin","vanlamp_head","vanlamp_reverse","vanlamp_tail","vanlamp_stop","vanlamp_corner_l","vanlamp_corner_r","vanlamp_blinker_l","vanlamp_blinker_r"]
const DOOR_SURFACES := ["olive","Clear glazing","cabin"]
const SHADED := ["olive","bumper","underside","steel"] # of the body: the shade of bake_van_shade.py is in their vertices
const MOST_TRIANGLES := 16200 # body, door and wipers
const MOST_SURFACES := 28 # with the four wheels
const AXLE_Z := 1.15 # half the wheelbase
const TRACK_X := 0.74 # the centre of a wheel
const FLOOR := 0.23 # the underside of the floor
const DROOP := 0.24 # how far a wheel hangs under the body
const INNER_LOCK := 48.4 # degrees: 40 of lab.gd and what the inner wheel of a curve turns more
const OUTER_LOCK := 31.6
const CASE := AABB(Vector3(0.05,-0.09,-0.26),Vector3(0.24,0.25,0.42)) # the transfer case, see axle_art.gd
const EYE := Vector3(-0.48,1.35,-1.235) # of the driver, see lab.gd
const HINGE := Vector3(0.950,0.0,-0.268) # of the side door
const OPEN := 1.24 # radians
const SWEEP := 0.71 # radians of a wiper, see winter_weather.gd
const RADIUS := 0.36 # of the physics
const WIDTH := 0.224 # of the tyre
const TAKEN_BACK := 0.1625 # the hub of the former wheel; the thruster of a folded wheel sits at 0.165
## Read from the right: these words must not stand in the repository themselves.
const FORBIDDEN := ["zau","зау","ksvonaylu","ксвоньялу","599093","nilmerg","dranysiv","toirtap"]
## Where a file was made is nobody's business either.
const TRACES := ["/users/","/home/","\\","file:",".blend",".glb",".png","lod0","lod1","lod2","v10"]
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func _run() -> void:
    if ResourceLoader.exists(WHEEL):
        wheel_budget()
        wheel_fits()
        wheel_is_everywhere()
    else:
        check(false,"wheel_budget, wheel_fits: there is no "+WHEEL)
    if [BODY,DOOR,WIPERS].all(func(path: String) -> bool: return ResourceLoader.exists(path)):
        var body := surfaces(BODY)
        var door := surfaces(DOOR)
        body_budget()
        body_materials()
        body_frame(body,door)
        lamps_by_side(body)
        mirror_symmetry(body,door)
        arches_closed(body)
        floor_closed(body)
        door_opening_closed(body,door)
        seams_closed(body,door)
        seams_hold(body,door)
        even_shading(body,door)
        old_parts(body)
        driver_sees(body,door)
        wipers_on_the_glass(body)
    else:
        for name: String in ["body_budget","body_materials","body_frame","lamps_by_side","mirror_symmetry","arches_closed","floor_closed","door_opening_closed","seams_closed","seams_hold","even_shading","old_parts","driver_sees","wipers_on_the_glass"]:
            check(false,name+": there is no van_body.glb, van_door.glb or van_wipers.glb")
    no_brand([WHEEL,BODY,DOOR,WIPERS,PARKED])
    print("VAN_MODEL failures=",failures)
    quit(int(failures != 0))

func only_mesh(path: String) -> MeshInstance3D:
    var scene: Node = load(path).instantiate()
    var parts := scene.find_children("*","MeshInstance3D",true,false)
    if scene is MeshInstance3D:
        parts.append(scene)
    check(parts.size() == 1,"%s is one mesh: %d" % [path.get_file(),parts.size()])
    root.add_child(scene)
    return parts[0]

func points(mesh: Mesh, surface: int) -> PackedVector3Array:
    return mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]

func from_axis(p: Vector3) -> float:
    return Vector2(p.y,p.z).length()

func wheel_budget() -> void:
    var part := only_mesh(WHEEL)
    var mesh := part.mesh
    check(part.name == &"VanWheel","wheel_budget: the node is %s" % part.name)
    var names: Array = range(mesh.get_surface_count()).map(func(i: int) -> String: return mesh.surface_get_material(i).resource_name)
    check(names == ["rubber","rim"],"wheel_budget: two surfaces, the tyre and what takes the paint: %s" % [names])
    var triangles := 0
    for i in mesh.get_surface_count():
        triangles += mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX].size()/3
    check(triangles <= 1850,"wheel_budget: %d triangles, at most 1850" % triangles)
    # The door of the van has plain materials seen from both sides, as the wheel has: one shader for all.
    var known := {}
    var door := only_mesh_of(DOOR)
    for i in door.get_surface_count():
        known[[ShaderWarmup._shader_of(door.surface_get_material(i)),door.surface_get_format(i)]] = true
    for i in mesh.get_surface_count():
        var material := mesh.surface_get_material(i) as StandardMaterial3D
        check(known.has([ShaderWarmup._shader_of(material),mesh.surface_get_format(i)]),"wheel_budget: %s needs no shader and no vertex format of its own" % names[i])
        check(material.albedo_texture == null and material.normal_texture == null,"wheel_budget: %s has no texture" % names[i])
        check(VanGrime.Tires.has(names[i]),"wheel_budget: %s takes the mud" % names[i])
    check(VanGrime.Tires.size() == names.size(),"wheel_budget: the mud asks for no surface that is gone: %s" % [VanGrime.Tires])
    part.queue_free()

func only_mesh_of(path: String) -> Mesh:
    var scene: Node = load(path).instantiate()
    var mesh: Mesh = scene.find_children("*","MeshInstance3D",true,false)[0].mesh if not scene is MeshInstance3D else scene.mesh
    scene.free()
    return mesh

func wheel_fits() -> void:
    var part := only_mesh(WHEEL)
    check(part.global_transform.is_equal_approx(Transform3D.IDENTITY),"wheel_fits: the axis is the X axis of the wheel")
    var mesh := part.mesh
    var tyre := points(mesh,0)
    var rim := points(mesh,1)
    var reach := 0.0
    var wide := 0.0
    var top := 0
    var foot := INF
    for p in tyre:
        reach = maxf(reach,from_axis(p))
        if from_axis(p) > 0.2:
            wide = maxf(wide,absf(p.x))
        if absf(p.x) < 0.09 and from_axis(p) > 0.3:
            foot = minf(foot,from_axis(p))
            top += int(from_axis(p) > RADIUS-0.002)
    check(absf(reach-RADIUS) <= 0.002,"wheel_fits: the radius is %.4f m" % reach)
    check(absf(wide*2.0-WIDTH) <= 0.004,"wheel_fits: the tyre is %.3f m wide" % (wide*2.0))
    check(top >= 100 and RADIUS-foot >= 0.012 and RADIUS-foot <= 0.022,"wheel_fits: the tread is modelled: lugs of %.0f mm with their feet in the tyre" % ((RADIUS-foot)*1000.0))
    var hub := 0.0
    for p in rim+tyre:
        if from_axis(p) <= AxleArt.TUBE:
            hub = maxf(hub,absf(p.x))
    # The beam ends at 0.60 m from the middle of the van, the centre of the wheel is at 0.74.
    var gap := AxleArt.HUB-hub-AxleArt.BEAM
    check(gap <= -0.005 and hub <= TAKEN_BACK,"wheel_fits: the hub goes %.1f mm over the end of the beam (hub to %.4f m)" % [-gap*1000.0,hub])
    # The game takes the same mesh on the left and on the right and turns neither.
    var there := {}
    for p in rim:
        there[Vector3i((p*2000.0).round())] = true
    var alone := 0
    for p in rim:
        var twin := Vector3i((Vector3(-p.x,p.y,p.z)*2000.0).round())
        var found := false
        for i in 27:
            found = found or there.has(twin+Vector3i(i%3-1,floori(i/3.0)%3-1,floori(i/9.0)-1))
        alone += int(not found)
    check(alone == 0,"wheel_fits: the disc has its outer side on both sides: %d points without a twin" % alone)
    part.queue_free()

func wheel_is_everywhere() -> void:
    var paths := [load("res://lab.gd").WHEEL_PATH]
    for user: String in ["van_variants.gd:STOCK_WHEEL"]: # a parked van has its wheels in art/van_parked.glb
        paths.append(load("res://"+user.get_slice(":",0)).get_script_constant_map()[user.get_slice(":",1)].resource_path)
    check(paths.all(func(path: String) -> bool: return path == WHEEL),"the driven van and the spare have this wheel: %s" % [paths])
    check(not FileAccess.file_exists(OLD_WHEEL),"the former wheel is in no package")

## The surfaces of a model by the names of their materials: corners and normals of the triangles in the frame of
## the body, and the same for rays.
func surfaces(path: String) -> Dictionary:
    var found := {}
    var scene: Node = load(path).instantiate()
    root.add_child(scene)
    var parts := scene.find_children("*","MeshInstance3D",true,false)
    if scene is MeshInstance3D:
        parts.append(scene)
    for part: MeshInstance3D in parts:
        for i in part.mesh.get_surface_count():
            var arrays := part.mesh.surface_get_arrays(i)
            var corners := PackedVector3Array()
            var normals := PackedVector3Array()
            for k: int in arrays[Mesh.ARRAY_INDEX]:
                corners.append(part.global_transform*arrays[Mesh.ARRAY_VERTEX][k])
                normals.append(part.global_basis*arrays[Mesh.ARRAY_NORMAL][k])
            var rays := TriangleMesh.new()
            rays.create_from_faces(corners)
            var coat: StandardMaterial3D = part.mesh.surface_get_material(i)
            found[coat.resource_name] = {"corners":corners,"normals":normals,"rays":rays,"one_sided":coat.cull_mode == BaseMaterial3D.CULL_BACK}
            if found[coat.resource_name].one_sided:
                found[coat.resource_name].twins = twins(corners)
    scene.free()
    return found

## The faces that lie back to back with another one at the same place, as round the windscreen: a ray meets either
## of the two, and one of them looks at it.
func twins(corners: PackedVector3Array) -> Dictionary:
    var at := {}
    var found := {}
    for i in range(0,corners.size(),3):
        var middle := (corners[i]+corners[i+1]+corners[i+2]).snapped(Vector3.ONE*0.0001)
        if at.has(middle) and (corners[i+1]-corners[i]).cross(corners[i+2]-corners[i]).dot((corners[at[middle]+1]-corners[at[middle]]).cross(corners[at[middle]+2]-corners[at[middle]])) < 0.0:
            found[i/3] = true
            found[at[middle]/3] = true
        at[middle] = i
    return found

## What one sees along a ray in some models: {"at","name","far"}, or nothing. `skip` holds names to look
## through. What is drawn from one side only is not there for a look at its back.
func meets(models: Array, from: Vector3, way: Vector3, skip := []) -> Dictionary:
    var best := {}
    for model: Dictionary in models:
        for name: String in model:
            if name in skip:
                continue
            var hit: Dictionary = model[name].rays.intersect_ray(from,way.normalized())
            while model[name].get("one_sided",false) and not hit.is_empty():
                var corner: int = hit.face_index*3
                if Plane(model[name].corners[corner],model[name].corners[corner+1],model[name].corners[corner+2]).normal.dot(way) < 0.0 or model[name].get("twins",{}).has(hit.face_index):
                    break
                hit = model[name].rays.intersect_ray(hit.position+way.normalized()*0.0002,way.normalized())
            if not hit.is_empty() and (best.is_empty() or from.distance_to(hit.position) < best.far):
                best = {"at":hit.position,"name":name,"far":from.distance_to(hit.position)}
    return best

func box_of(corners: PackedVector3Array) -> AABB:
    var box := AABB(corners[0],Vector3.ZERO)
    for p in corners:
        box = box.expand(p)
    return box

func body_budget() -> void:
    var triangles := {}
    var count := 0
    for path: String in [BODY,DOOR,WIPERS,WHEEL]:
        var model := surfaces(path)
        var total := 0
        for name: String in model:
            total += model[name].corners.size()/3
        triangles[path] = total
        count += surface_count(path)*(4 if path == WHEEL else 1)
    var driven: int = triangles[BODY]+triangles[DOOR]+wiper_triangles()
    print("van_model: triangles of the body %d, of the door %d, of the wipers %d" % [triangles[BODY],triangles[DOOR],wiper_triangles()])
    check(driven <= MOST_TRIANGLES,"body_budget: %d triangles without wheels and axles, at most %d" % [driven,MOST_TRIANGLES])
    check(count <= MOST_SURFACES,"body_budget: %d surfaces with the four wheels, at most %d" % [count,MOST_SURFACES])
    var size := 0
    for path: String in [BODY,DOOR,WIPERS]:
        size += FileAccess.get_file_as_bytes(path).size()
    check(size < FORMER_BYTES,"body_budget: the files have %d kB, the former ones had %d kB" % [size/1024,FORMER_BYTES/1024])

func meshes(path: String) -> Array[Mesh]:
    var scene: Node = load(path).instantiate()
    var found: Array[Mesh] = []
    if scene is MeshInstance3D:
        found.append(scene.mesh)
    for part: MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
        found.append(part.mesh)
    scene.free()
    return found

## All the materials of the former van, as far as the engine compiles a shader of its own: seen from both sides, with the
## colours of the vertices or without them, and the glass.
func former_shaders() -> Array[StandardMaterial3D]:
    var plain := StandardMaterial3D.new()
    plain.cull_mode = BaseMaterial3D.CULL_DISABLED
    var tinted := plain.duplicate() as StandardMaterial3D
    tinted.vertex_color_use_as_albedo = true
    var glass := plain.duplicate() as StandardMaterial3D
    glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
    return [plain,tinted,glass]

func surface_count(path: String) -> int:
    return meshes(path).reduce(func(sum: int, mesh: Mesh) -> int: return sum+mesh.get_surface_count(),0)

func wiper_triangles() -> int:
    return meshes(WIPERS).reduce(func(sum: int, mesh: Mesh) -> int: return sum+mesh.get_faces().size()/3,0)

func body_materials() -> void:
    var known := {}
    for stock in former_shaders():
        known[[ShaderWarmup._shader_of(stock),stock.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED]] = true
    var batch: StandardMaterial3D = PropBatch.new().matte_skin
    for path: String in [BODY,DOOR]:
        var all := meshes(path)
        check(all.size() == 1,"body_materials: %s is one mesh" % path.get_file())
        var mesh := all[0]
        var names: Array = range(mesh.get_surface_count()).map(func(i: int) -> String: return mesh.surface_get_material(i).resource_name)
        check(names == (BODY_SURFACES if path == BODY else DOOR_SURFACES),"body_materials: %s has %s" % [path.get_file(),names])
        for i in mesh.get_surface_count():
            var material := mesh.surface_get_material(i) as StandardMaterial3D
            var coloured := mesh.surface_get_arrays(i)[Mesh.ARRAY_COLOR] != null
            check(coloured == (names[i] == "cabin" or path == BODY and names[i] in SHADED),"body_materials: %s %s: colours in the vertices only for the cabin and the shade of the body" % [path.get_file(),names[i]])
            if names[i] == "cabin":
                check(ShaderWarmup._shader_of(material) == ShaderWarmup._shader_of(batch) and material.albedo_color.is_equal_approx(Color.WHITE),"body_materials: the cabin has the shader of the batches of prop_batch.gd")
                var tints := {}
                for tint: Color in mesh.surface_get_arrays(i)[Mesh.ARRAY_COLOR]:
                    tints[tint] = true
                check(path == DOOR or tints.size() >= 10,"body_materials: %d colours in the cabin" % tints.size())
                # The renderer of the game takes the colour of a vertex as it takes albedo_color.
                var missed := FORMER_COLOURS.keys().filter(func(name: String) -> bool: return not tints.keys().any(func(tint: Color) -> bool: return absf(tint.r-FORMER_COLOURS[name].r)+absf(tint.g-FORMER_COLOURS[name].g)+absf(tint.b-FORMER_COLOURS[name].b) < 0.01))
                check(path == DOOR or missed.is_empty(),"body_materials: the cabin keeps the colours of the former one, all but %s" % [missed])
            else:
                check(known.has([ShaderWarmup._shader_of(material),names[i] == "Clear glazing"]),"body_materials: %s needs no shader of its own" % names[i])
            check(FORMER_FORMATS.has(mesh.surface_get_format(i)),"body_materials: %s has a vertex format of the former van" % names[i])
            check(material.albedo_texture == null and material.normal_texture == null,"body_materials: %s has no texture" % names[i])

## The place in the frame of the game: nose to -Z, the wheel centres at y 0 and z +-1.15.
func body_frame(body: Dictionary, door: Dictionary) -> void:
    var shell := box_of(body["olive"].corners)
    check(shell.position.distance_to(Vector3(-0.94,0.10,-2.08)) < 0.05 and shell.end.distance_to(Vector3(0.94,1.70,2.12)) < 0.05,"body_frame: the shell reaches from %.3v to %.3v" % [shell.position,shell.end])
    var side := box_of(door["olive"].corners)
    check(side.position.x > 0.7 and side.position.z > HINGE.z and side.end.z < 0.67,"body_frame: the side door stands in its opening: %.3v to %.3v" % [side.position,side.end])


func lamps_by_side(body: Dictionary) -> void:
    for name: String in ["blinker","corner"]:
        for side: String in ["l","r"]:
            var way := -1.0 if side == "l" else 1.0
            var corners: PackedVector3Array = body["vanlamp_%s_%s" % [name,side]].corners
            check(Array(corners).all(func(p: Vector3) -> bool: return p.x*way > 0.5),"lamps_by_side: vanlamp_%s_%s is on the %s" % [name,side,"left" if side == "l" else "right"])
    var rear := func(name: String) -> Array: return Array(body[name].corners).filter(func(p: Vector3) -> bool: return p.z > 2.05 and p.y < 1.0 and p.x < -0.5).map(func(p: Vector3) -> float: return p.y)
    var amber: Array = rear.call("vanlamp_blinker_l")
    var tail: Array = rear.call("vanlamp_tail")
    var stop: Array = rear.call("vanlamp_stop")
    check(not amber.is_empty() and not tail.is_empty() and not stop.is_empty() and amber.min() > tail.max() and tail.min() > stop.max(),"lamps_by_side: at the rear the blinker is over the tail lamp and that over the brake lamp")
    check(Array(body["vanlamp_stop"].corners).any(func(p: Vector3) -> bool: return p.y > 1.45),"lamps_by_side: the third brake lamp at the roof is a brake lamp")
    check(Array(body["vanlamp_head"].corners).all(func(p: Vector3) -> bool: return p.z < -1.9),"lamps_by_side: the headlamps are in front")
    check(Array(body["vanlamp_reverse"].corners).all(func(p: Vector3) -> bool: return p.z > 2.1 and p.x < 0.0),"lamps_by_side: the reversing lamp is at the rear on the left")
    check(Array(body["vanlamp_blinker_l"].corners).any(func(p: Vector3) -> bool: return p.z < 0.0),"lamps_by_side: the repeaters on the sides blink too")

## The points of `corners` without a twin within 3 mm across the middle of the van.
func alone(corners: PackedVector3Array, others: PackedVector3Array) -> int:
    var count := 0
    for p in corners:
        var twin := Vector3(-p.x,p.y,p.z)
        count += int(not Array(others).any(func(other: Vector3) -> bool: return twin.distance_to(other) < 0.003))
    return count

func mirror_symmetry(body: Dictionary, door: Dictionary) -> void:
    for pair: Array in [["vanlamp_head","vanlamp_head"],["vanlamp_tail","vanlamp_tail"],["vanlamp_stop","vanlamp_stop"],["vanlamp_corner_l","vanlamp_corner_r"],["vanlamp_blinker_l","vanlamp_blinker_r"]]:
        var odd := alone(body[pair[0]].corners,body[pair[1]].corners)
        check(odd == 0,"mirror_symmetry: %s and %s, %d points without a twin" % [pair[0],pair[1],odd])
    # The sides of the shell, without the two fillers, which are not opposite each other.
    var worst := 0.0
    var where := Vector3.ZERO
    for i in 40:
        for j in 14:
            var p := Vector3(2.0,0.15+j*0.1,-1.95+i*0.1)
            if p.y > 0.38 and p.y < 0.64 and p.z > -0.65 and p.z < 0.13:
                continue
            var right := meets([body,door],p,Vector3.LEFT,["cabin","steel","bumper","underside","vanlamp_blinker_l","vanlamp_blinker_r"])
            p.x = -2.0
            var left := meets([body,door],p,Vector3.RIGHT,["cabin","steel","bumper","underside","vanlamp_blinker_l","vanlamp_blinker_r"])
            if right.is_empty() != left.is_empty():
                worst = INF
                where = p
            elif not right.is_empty() and right.at.x > 0.7 and absf(right.at.x+left.at.x) > worst:
                worst = absf(right.at.x+left.at.x)
                where = p
    check(worst < 0.012,"mirror_symmetry: the sides differ by %.1f mm at most, at %.2v" % [worst*1000.0,where])

func arches_closed(body: Dictionary) -> void:
    var skip := ["bumper"] # the mud flaps
    for sx: float in [-1.0,1.0]:
        for sz: float in [-1.0,1.0]:
            var label := "%s %s" % ["front" if sz < 0.0 else "rear","left" if sx < 0.0 else "right"]
            # Wherever one looks from the hanging wheel up and to the inside, there is the liner. Only the
            # flattest looks pass under the floor, and what they meet there hangs under it.
            var open := 0
            var last := Vector3.ZERO
            for k in 5:
                var from := Vector3(sx*(TRACK_X-0.10+0.04*k),-DROOP+0.05,sz*AXLE_Z+(k-2)*0.12)
                for up in range(20,91,10):
                    for turn in range(-60,61,15):
                        var flat := deg_to_rad(turn)
                        var way := Vector3(-sx*cos(flat)*cos(deg_to_rad(up)),sin(deg_to_rad(up)),sin(flat)*cos(deg_to_rad(up)))
                        var hit := meets([body],from,way,skip)
                        var under: bool = up == 20 if hit.is_empty() else hit.at.y < FLOOR
                        if not under and (hit.is_empty() or not hit.name in ["underside","olive"] or hit.at.y > 0.45):
                            open += 1
                            last = way
            check(open == 0,"arches_closed: %s: %d of 360 looks from the hanging wheel leave the arch, the last along %.2v" % [label,open,last])
            # Nothing of the body stands where the wheel goes, from hanging down to pushed up.
            # In a curve to the left both front wheels turn round +Y and the left one is the inner one.
            var struck := {}
            for turn: float in ([-OUTER_LOCK,-0.5*OUTER_LOCK,0.0,0.5*INNER_LOCK,INNER_LOCK] if sz < 0.0 else [0.0]):
                for y: float in [0.0,-0.08,-0.16,-DROOP]:
                    var hub := Transform3D(Basis(Vector3.UP,deg_to_rad(-sx*turn)),Vector3(sx*TRACK_X,y,sz*AXLE_Z))
                    for a in range(0,360,12):
                        for side: float in [-0.092,0.0,0.092]:
                            var rim := hub*Vector3(side,RADIUS*cos(deg_to_rad(a)),RADIUS*sin(deg_to_rad(a)))
                            for name: String in body:
                                if not body[name].rays.intersect_segment(hub*Vector3(side,0,0),rim).is_empty():
                                    struck[name] = struck.get(name,0)+1
            check(struck.is_empty(),"arches_closed: %s: the wheel goes through nothing, also at full lock: %s" % [label,struck])
    # A van in the air shows its floor and nothing of the cabin.
    var through := 0
    var spot := Vector3.ZERO
    for i in 33:
        for j in 76:
            var to := Vector3(-0.80+i*0.05,FLOOR,-1.85+j*0.05)
            for way: Vector3 in [Vector3(0,1,0),Vector3(0.6,1,0),Vector3(-0.6,1,0),Vector3(0,1,0.8),Vector3(0,1,-0.8)]:
                var hit := meets([body],to-way,way)
                if hit.is_empty() or hit.at.y > 0.45:
                    through += 1
                    spot = to
    check(through == 0,"arches_closed: %d of %d looks from below go through the floor, the last at %.2v" % [through,33*76*5,spot])

## From below, line by line from end to end and from side to side: between the first and the last thing that one
## meets, which are the lower edges of the shell, no look goes past the floor and into the body. The looks start
## beside the full millimetres: a ray exactly along the common edge of two triangles may slip through by rounding.
func floor_closed(body: Dictionary) -> void:
    for lines: Array in [
        ["along",Vector3(-0.8604,-0.3,-2.2007),Vector3(0,0,0.003),1500,Vector3(0.04,0,0),44],
        ["across",Vector3(-0.9907,-0.3,-2.0604),Vector3(0.003,0,0),661,Vector3(0,0,0.04),104]]:
        var open := 0
        var last := Vector3.ZERO
        for aslant: float in [0.0,-0.5,0.5]:
            var way: Vector3 = Vector3.UP+lines[2].normalized()*aslant
            for j: int in lines[5]:
                var heights := PackedFloat32Array()
                var closed := []
                for i: int in lines[3]:
                    var hit := meets([body],lines[1]+lines[4]*j+lines[2]*i-lines[2].normalized()*aslant*0.5,way,["bumper","steel"])
                    heights.append(INF if hit.is_empty() else hit.at.y)
                    if heights[i] < 0.29 and hit.name in ["olive","underside"]:
                        closed.append(i)
                for i: int in (range(closed[0],closed[-1]) if closed.size() > 0 else []):
                    if heights[i] > 0.45:
                        open += 1
                        last = lines[1]+lines[4]*j+lines[2]*i
        check(open == 0,"floor_closed: %s: %d of %d looks from below go past the floor, the last from %.3v" % [lines[0],open,lines[3]*lines[5]*3,last])

func door_opening_closed(body: Dictionary, door: Dictionary) -> void:
    # Shut: rays over the door and round it end at the skin or in the seam, not in the cabin.
    var deep := 0
    var last := Vector3.ZERO
    var looked := 0
    for i in 101:
        for j in 141:
            var from := Vector3(1.5,0.12+j*0.01,-0.30+i*0.01)
            for way: Vector3 in [Vector3(-1,0,0),Vector3(-1,-0.15,0)]:
                if from.y+way.y*0.57 < 0.12: # under the sill
                    continue
                looked += 1
                var hit := meets([body,door],from,way)
                var line := 0.93 if from.y < 0.95 else 0.80
                if hit.is_empty() or hit.at.x < line-0.065:
                    deep += 1
                    last = from
    check(deep == 0,"door_opening_closed: %d of %d looks at the shut door go through a seam, the last from %.2v" % [deep,looked,last])
    # Open: the edge of the opening is closed all round: what one sees there is the van and not the road behind it.
    var swing := Transform3D(Basis(Vector3.UP,OPEN),HINGE)*Transform3D(Basis.IDENTITY,-HINGE)
    var holes := 0
    for i in 24:
        for j in 36:
            var to := Vector3(0.85,0.18+j*0.038,-0.24+i*0.038)
            for from: Vector3 in [Vector3(3.0,1.2,0.2),Vector3(2.4,0.5,1.6),Vector3(2.4,1.5,-1.4)]:
                if meets([body],from,to-from).is_empty():
                    holes += 1
                    last = to
    check(holes == 0,"door_opening_closed: %d looks into the open doorway go through the van, the last through %.2v" % [holes,last])
    var wing := box_of(PackedVector3Array(Array(door["olive"].corners).map(func(p: Vector3) -> Vector3: return swing*p)))
    check(wing.position.x > 0.80 and wing.end.x > 1.7,"door_opening_closed: opened by %.2f rad the door stands outside: x %.3f to %.3f" % [OPEN,wing.position.x,wing.end.x])

## Across the walls, row by row: nowhere goes a look much further in than those 3 cm to the left and to the right
## of it that meet the wall, or the dark lining of an arch. What is that narrow is a seam with nothing behind it.
## In front some looks go past the van, between it and its mirrors. A lighter model may let a `few` of them through.
func seams_closed(body: Dictionary, door: Dictionary, few := {}) -> void:
    for wall: Array in [
        ["left",Vector3(-1.5,0.36,-1.80),Vector3(0,0,0.005),740,Vector3(0,0.04,0),29,Vector3(1,0,0)],
        ["right",Vector3(1.5,0.36,-1.80),Vector3(0,0,0.005),740,Vector3(0,0.04,0),29,Vector3(-1,0,0)],
        ["left, upright",Vector3(-1.5,0.40,-1.58),Vector3(0,0.005,0),221,Vector3(0,0,0.06),54,Vector3(1,0,0)],
        ["right, upright",Vector3(1.5,0.40,-1.58),Vector3(0,0.005,0),221,Vector3(0,0,0.06),54,Vector3(-1,0,0)],
        ["front",Vector3(-0.85,0.26,-2.7),Vector3(0.005,0,0),341,Vector3(0,0.04,0),33,Vector3(0,0,1)],
        ["front, upright",Vector3(-0.80,0.22,-2.7),Vector3(0,0.005,0),262,Vector3(0.04,0,0),41,Vector3(0,0,1)],
        ["rear",Vector3(-0.85,0.34,2.7),Vector3(0.005,0,0),341,Vector3(0,0.04,0),30,Vector3(0,0,-1)],
        ["rear, upright",Vector3(-0.68,0.335,2.7),Vector3(0,0.005,0),240,Vector3(0.04,0,0),35,Vector3(0,0,-1)]]:
        var open := 0
        var last := Vector3.ZERO
        for aslant: float in [0.0,-0.5,0.5]:
            var way: Vector3 = wall[6]+wall[2].normalized()*aslant
            for j: int in wall[5]:
                var far := PackedFloat32Array()
                for i: int in wall[3]:
                    var from: Vector3 = wall[1]+wall[4]*j+wall[2]*i-wall[2].normalized()*aslant*0.6
                    var hit := meets([body,door],from,way)
                    var past := hit.is_empty() and absf(from.x+way.x*1.1) > 0.84
                    far.append(0.0 if past or hit.get("name") == "underside" else hit.get("far",9.0))
                for i in range(6,far.size()-6):
                    if minf(far[i-6],far[i+6]) > 0.5*way.length() and far[i] > maxf(far[i-6],far[i+6])+0.06: # less far is a mirror
                        open += 1
                        last = wall[1]+wall[4]*j+wall[2]*i
        check(open <= few.get(wall[0],0),"seams_closed: %s: %d of %d looks go through a seam, the last from %.3v" % [wall[0],open,wall[3]*wall[5]*3,last])

## On the screen of a phone a pixel is 11 mm wide 7 m away, and a finer line falls apart into dashes. Aslant a seam
## looks a third narrower. The seams round the doors are dark and wide enough to hold as lines.
func seams_hold(body: Dictionary, door: Dictionary) -> void:
    var thin := {}
    var widths := []
    for seam: Array in [
        ["before the left front door",Vector3(-1.5,0.6,-1.798),Vector3.RIGHT],["before the right front door",Vector3(1.5,0.6,-1.798),Vector3.LEFT],
        ["behind the left front door",Vector3(-1.5,0.7,-0.823),Vector3.RIGHT],["behind the right front door",Vector3(1.5,0.7,-0.823),Vector3.LEFT],
        ["before the side door",Vector3(1.5,0.7,-0.265),Vector3.LEFT],["behind the side door",Vector3(1.5,0.7,0.661),Vector3.LEFT],
        ["left of the rear doors",Vector3(-0.712,0.8,2.7),Vector3.FORWARD],["between the rear doors",Vector3(0.0,0.8,2.7),Vector3.FORWARD],["right of the rear doors",Vector3(0.712,0.8,2.7),Vector3.FORWARD]]:
        var along: Vector3 = Vector3.BACK if seam[2].z == 0.0 else Vector3.RIGHT
        var dark := 0
        for i in range(-50,51):
            dark += int(meets([body,door],seam[1]+along*i*0.0005,seam[2]).get("name","") == "cabin")
        widths.append(dark*0.5)
        if dark < 26:
            thin[seam[0]] = dark*0.5
    check(thin.is_empty(),"seams_hold: %s mm of dark in the seams round the doors, too fine: %s" % [widths,thin])

## The shading normal of the paint that one meets on the first metre of a ray, or nothing.
func shading(paint: Dictionary, from: Vector3, way: Vector3) -> Vector3:
    var hit: Dictionary = paint.rays.intersect_segment(from,from+way)
    if hit.is_empty():
        return Vector3.ZERO
    var corner: int = hit.face_index*3
    var share := Geometry3D.get_triangle_barycentric_coords(hit.position,paint.corners[corner],paint.corners[corner+1],paint.corners[corner+2])
    return (paint.normals[corner]*share.x+paint.normals[corner+1]*share.y+paint.normals[corner+2]*share.z).normalized()

## Along a level line the normals of a pressed wall lean all the same way: where the lean jumps from triangle to
## triangle, the paint has blotches. On the flat walls the whole line counts, on the round ends 10 cm of it.
func even_shading(body: Dictionary, door: Dictionary) -> void:
    var hollow := func(p: Vector3) -> bool: # fillers, louvres, headlamps, corner lamps
        return (absf(p.x) > 0.8 and ((p.z > -0.62 and p.z < 0.11 and p.y > 0.40 and p.y < 0.62) or (p.z > -0.60 and p.z < -0.44 and p.y > 0.72 and p.y < 0.90))) \
            or (p.z < -1.8 and (Vector2(absf(p.x)-0.596,p.y-0.676).length() < 0.17 or Vector2(absf(p.x)-0.658,p.y-0.430).length() < 0.07))
    for wall: Array in [
        # name, surface, start of the line, its end, lowest and highest line, way of the looks, length that counts, degrees
        ["left side",body,Vector3(-1.5,0,-0.80),Vector3(-1.5,0,1.60),0.30,1.50,Vector3.RIGHT,9.0,4.0],
        ["right side before the door",body,Vector3(1.5,0,-0.80),Vector3(1.5,0,-0.30),0.30,1.50,Vector3.LEFT,9.0,4.0],
        ["right side behind the door",body,Vector3(1.5,0,0.69),Vector3(1.5,0,1.60),0.30,1.50,Vector3.LEFT,9.0,4.0],
        ["side door",door,Vector3(1.5,0,-0.24),Vector3(1.5,0,0.64),0.30,1.50,Vector3.LEFT,9.0,4.0],
        ["left rear door",body,Vector3(-0.66,0,2.7),Vector3(-0.03,0,2.7),0.36,1.48,Vector3.FORWARD,9.0,4.0],
        ["right rear door",body,Vector3(0.03,0,2.7),Vector3(0.66,0,2.7),0.36,1.48,Vector3.FORWARD,9.0,4.0],
        ["left front door",body,Vector3(-1.5,0,-1.50),Vector3(-1.5,0,-0.85),0.30,1.08,Vector3.RIGHT,9.0,4.0],
        ["right front door",body,Vector3(1.5,0,-1.50),Vector3(1.5,0,-0.85),0.30,1.08,Vector3.LEFT,9.0,4.0],
        ["nose",body,Vector3(-0.80,0,-2.7),Vector3(0.80,0,-2.7),0.64,1.00,Vector3.BACK,0.10,5.0],
        ["nose left of the grille",body,Vector3(-0.85,0,-2.7),Vector3(-0.49,0,-2.7),0.30,0.64,Vector3.BACK,0.10,5.0],
        ["nose right of the grille",body,Vector3(0.49,0,-2.7),Vector3(0.85,0,-2.7),0.30,0.64,Vector3.BACK,0.10,5.0],
        ["left side before the corner",body,Vector3(-1.5,0,1.60),Vector3(-1.5,0,1.97),0.30,1.50,Vector3.RIGHT,0.10,4.0],
        ["right side before the corner",body,Vector3(1.5,0,1.60),Vector3(1.5,0,1.97),0.30,1.50,Vector3.LEFT,0.10,4.0],
        ["left rear corner",body,Vector3(-0.90,0,2.7),Vector3(-0.76,0,2.7),0.30,1.48,Vector3.FORWARD,0.10,3.0],
        ["right rear corner",body,Vector3(0.76,0,2.7),Vector3(0.90,0,2.7),0.30,1.48,Vector3.FORWARD,0.10,3.0]]:
        var worst := 0.0
        var where := Vector3.ZERO
        var start: Vector3 = wall[2]
        var along: Vector3 = (wall[3]-start).normalized()
        var count := int(start.distance_to(wall[3])/0.01)+1
        for j in int((wall[5]-wall[4])/0.01)+1:
            var leans := []
            for i in count:
                var from: Vector3 = start+along*0.01*i+Vector3.UP*(wall[4]+j*0.01)
                if hollow.call(from+wall[6]*0.6):
                    continue
                var normal := shading(wall[1].olive,from,wall[6])
                if normal.dot(wall[6]) < -0.25: # not a fold at an edge, nor the wall behind a window
                    leans.append([i*0.01,rad_to_deg(asin(normal.y))])
            for a: Array in leans:
                for b: Array in leans:
                    if b[0] > a[0] and b[0]-a[0] <= wall[7] and absf(a[1]-b[1]) > worst:
                        worst = absf(a[1]-b[1])
                        where = start+along*a[0]+Vector3.UP*(wall[4]+j*0.01)
        check(worst <= wall[8],"even_shading: %s: along a level line the normals lean by %.1f degrees more or less, at most %.1f; the worst line at %.2v" % [wall[0],worst,wall[8],where])

func inside(corners: PackedVector3Array, box: AABB) -> int:
    var count := 0
    for i in range(0,corners.size(),3):
        count += int(box.has_point(corners[i]) and box.has_point(corners[i+1]) and box.has_point(corners[i+2]))
    return count

## The axles and the shafts are drawn by axle_art.gd, the model has none; its exhaust bends over the rear beam.
func old_parts(body: Dictionary) -> void:
    var case := inside(body["underside"].corners,CASE.grow(0.01))
    check(case > 100,"old_parts: the transfer case of the game is there: %d triangles" % case)
    check(CASE.has_point(AxleArt.PINS[0]) and CASE.has_point(AxleArt.PINS[1]),"old_parts: both shafts aim inside it")
    var fixed := 0
    for name: String in body:
        for z: float in [-AXLE_Z,AXLE_Z]:
            fixed += inside(body[name].corners,AABB(Vector3(-0.63,-0.07,z-0.07),Vector3(1.26,0.14,0.14)))
            fixed += inside(body[name].corners,AABB(Vector3(0.0,-0.17,z-0.17),Vector3(0.38,0.34,0.34)))
        fixed += inside(body[name].corners,AABB(Vector3(-0.02,-0.08,0.2),Vector3(0.36,0.12,0.7)))
    check(fixed == 0,"old_parts: no axle and no shaft in the model: %d triangles" % fixed)

func driver_sees(body: Dictionary, door: Dictionary) -> void:
    var way := func(yaw: float, pitch: float) -> Vector3: return Basis.from_euler(Vector3(deg_to_rad(pitch),deg_to_rad(yaw),0))*Vector3.FORWARD
    var blocked := {}
    for yaw in range(-40,29,4): # from pillar to pillar, and up to the sun visors
        for pitch in range(-17,13,2):
            var hit := meets([body,door],EYE,way.call(yaw,pitch))
            if hit.is_empty() or hit.name != "Clear glazing":
                blocked["%d,%d" % [yaw,pitch]] = "nothing" if hit.is_empty() else hit.name
    check(blocked.is_empty(),"driver_sees: the road through the glass, in the way at yaw,pitch: %s" % [blocked])
    var below := {}
    for yaw in range(-40,29,4):
        var hit := meets([body,door],EYE,way.call(yaw,-36))
        below["nothing" if hit.is_empty() else hit.name] = true
    check(below.keys() == ["cabin"],"driver_sees: the wheel and the dashboard below it: %s" % [below.keys()])

## Each blade lies on the glass when it rests and when it has swept up.
func wipers_on_the_glass(body: Dictionary) -> void:
    var scene: Node = load(WIPERS).instantiate()
    root.add_child(scene)
    for side: String in ["Left","Right"]:
        var pivot := scene.find_child("StockWiper"+side,true,false) as Node3D
        var part := scene.find_child("StockWiper%sGeometry" % side,true,false) as MeshInstance3D
        check(pivot != null and part != null and part.get_parent() == pivot and part.mesh.get_surface_count() == 1,"wipers_on_the_glass: %s: a pivot with one surface" % side)
        if pivot == null or part == null:
            continue
        check(pivot.position.x*(-1.0 if side == "Left" else 1.0) > 0.4,"wipers_on_the_glass: %s is on its side" % side)
        var rest := pivot.basis
        var way := 1.0 if side == "Left" else -1.0
        for step in 5:
            pivot.basis = rest*Basis(Vector3.BACK,way*SWEEP*step/4.0)
            var near := INF
            var far := 0.0
            var off := 0
            for p: Vector3 in part.mesh.get_faces():
                var at := part.global_transform*p
                if at.distance_to(pivot.global_position) < 0.12:
                    continue
                var hit := meets([{"glass":body["Clear glazing"]}],at+Vector3(0,0,-0.3),Vector3.BACK)
                if hit.is_empty() or hit.at.z > 0.0:
                    off += 1
                    continue
                near = minf(near,hit.at.z-at.z)
                far = maxf(far,hit.at.z-at.z)
            check(off == 0 and near > 0.0 and far < 0.075,"wipers_on_the_glass: %s at %.2f rad: %.0f to %.0f mm before the glass, %d points beside it" % [side,SWEEP*step/4.0,near*1000.0,far*1000.0,off])
    scene.free()

## Every key and every text of the description of a GLB.
func texts(value: Variant, found := PackedStringArray()) -> PackedStringArray:
    if value is Dictionary:
        for key: Variant in value:
            found.append(str(key))
            texts(value[key],found)
    elif value is Array:
        for item: Variant in value:
            texts(item,found)
    elif value is String:
        found.append(value)
    return found

func broken(all: PackedStringArray) -> Array:
    var words: Array = FORBIDDEN.map(func(word: String) -> String: return word.reverse())+TRACES
    return Array(all).filter(func(text: String) -> bool: return words.any(func(word: String) -> bool: return text.to_lower().contains(word)))

func no_brand(files: Array) -> void:
    check(broken(PackedStringArray(["rubber","A "+FORBIDDEN[0].reverse().to_upper()+" wheel"])).size() == 1,"no_brand: a make would be found")
    for path: String in files:
        var bytes := FileAccess.get_file_as_bytes(path)
        if bytes.size() < 20:
            check(false,"no_brand: there is no "+path)
            continue
        var length := bytes.decode_u32(12)
        var head: Variant = JSON.parse_string(bytes.slice(20,20+length).get_string_from_utf8())
        var all := texts(head)
        check(head is Dictionary and all.size() > 10 and broken(all).is_empty(),"no_brand: %d texts in %s, bad ones %s" % [all.size(),path.get_file(),broken(all)])
        check(not all.has("extras") and not head.has("images"),"no_brand: %s has no extras and no picture" % path.get_file())
