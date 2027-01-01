extends SceneTree
## The steam engine at the station «Тихая»: the model and its budget, its place on the rails, the smoke, the lamps at
## night, and a van that runs into it.
const MODEL := "res://art/steam_engine.glb"
const SCRIPT := "res://steam_engine.gd"
const ShaderWarmup = preload("res://shader_warmup.gd")
const Layout = preload("res://exploration_layout.gd")
const Taxi = preload("res://shark_taxi.gd")
const Routes = preload("res://bus_routes.gd")
const TRACK_Z := 637.0
const GAUGE := 1.52

class CapturedTerrain extends "res://expedition_terrain.gd":
    var boxes: Array[AABB] = [] # of everything by the track, without what lies along it
    var rails: Array[AABB] = []
    var sleepers: Array[AABB] = []
    var wheels := {} # of the wagons: centre -> the box round all slabs of one
    var wagons: Array[AABB] = [] # everything else on the track
    func _flush() -> void:
        for batch: Array in _entries.values():
            for item: Array in batch[1]:
                var at: Transform3D = item[0]
                if at.origin.z<605.0 or at.origin.z>665.0 or at.origin.x<150.0 or at.origin.x>340.0: continue
                var bounds: AABB = at*(_prop[batch[0]] as Mesh).get_aabb()
                if absf(at.origin.z-TRACK_Z)>3.0: boxes.append(bounds)
                elif bounds.size.x>2.8 and bounds.size.x<3.1 and bounds.size.z<0.2: rails.append(bounds)
                elif bounds.size.z>2.4 and bounds.size.x<0.4 and bounds.size.y<0.2: sleepers.append(bounds)
                elif batch[0]=="box" and is_equal_approx(at.basis.y.length(),0.95):
                    var centre := at.origin.snappedf(0.001)
                    wheels[centre] = bounds.merge(wheels[centre]) if wheels.has(centre) else bounds
                else: wagons.append(bounds)
        super._flush()

var failures := 0
var course: Node3D
var engine: Node3D
var near: MeshInstance3D
var points: PackedVector3Array # of the near mesh, in its own frame: x forward from the leading axle, y up from the rails

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n: await physics_frame

func triangles(mesh: Mesh) -> int:
    var total := 0
    for i in mesh.get_surface_count(): total += mesh.surface_get_array_index_len(i)/3
    return total

func vertices(mesh: Mesh) -> PackedVector3Array:
    var all := PackedVector3Array()
    for i in mesh.get_surface_count(): all.append_array(mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX])
    return all

func _probe() -> void:
    check(ResourceLoader.exists(MODEL) and ResourceLoader.exists(SCRIPT),"there is a model of the engine")
    if failures>0:
        quit(1)
        return
    course = CapturedTerrain.new()
    root.add_child(course)
    current_scene = course
    await ticks(2)
    engine = course.find_child("SteamEngine",true,false) as Node3D
    check(engine!=null,"the engine stands at the station")
    if engine==null:
        quit(1)
        return
    near = engine.get_node("near")
    points = vertices(near.mesh)
    _budget()
    _outline()
    _on_the_rails()
    _wagons()
    _smoke()
    _room()
    _hull()
    course.queue_free()
    await ticks(2)
    await _in_the_game()
    quit(int(failures>0))

func _budget() -> void:
    var far: MeshInstance3D = engine.get_node("far")
    var glow: MeshInstance3D = engine.get_node("glow")
    check(triangles(near.mesh)<=7000 and near.mesh.get_surface_count()<=4,"near: %d triangles, %d surfaces" % [triangles(near.mesh),near.mesh.get_surface_count()])
    check(triangles(far.mesh)<=1000 and far.mesh.get_surface_count()<=2,"far: %d triangles, %d surfaces" % [triangles(far.mesh),far.mesh.get_surface_count()])
    check(FileAccess.get_file_as_bytes(MODEL).size()<=524288,"the file is not larger than half a megabyte")
    check(near.visibility_range_end>=60.0 and near.visibility_range_end<=90.0 and far.visibility_range_begin==near.visibility_range_end
        and near.visibility_range_begin==0.0 and far.visibility_range_end==0.0,"one of the two is drawn at any distance, the change is at %.0f m" % near.visibility_range_end)
    var outline := near.mesh.get_aabb()
    var coarse := far.mesh.get_aabb()
    check(outline.position.distance_to(coarse.position)<0.1 and outline.end.distance_to(coarse.end)<0.1,"both have one outline: %s, %s" % [outline,coarse])
    check(outline.get_center().distance_to(coarse.get_center())<0.001,"and one middle, so there is no gap at the change")
    # One pass of the sun's shadow draws the coarse mesh alone.
    var casters := engine.find_children("*","MeshInstance3D",true,false).filter(func(part: MeshInstance3D) -> bool:
        return part.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
    check(casters.size()==1 and triangles(casters[0].mesh)<=1000 and casters[0].cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
        "the shadow is that of the coarse mesh: %s" % [casters.map(func(part: Node) -> String: return part.name)])
    for part: MeshInstance3D in [near,far,glow]:
        for i in part.mesh.get_surface_count():
            var paint := part.get_active_material(i) as StandardMaterial3D
            check(paint!=null and paint.albedo_texture==null and paint.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"%s: flat colours, no texture" % part.name)

## What makes the series: its length, the wheels one behind five, a chimney that is no higher than the real one.
func _outline() -> void:
    var bounds := near.mesh.get_aabb()
    check(absf(bounds.size.x-23.72)<0.35,"engine and tender are %.2f m long over the couplers, as the real ones (23.72)" % bounds.size.x)
    check(bounds.size.y>4.9 and bounds.size.y<5.3 and bounds.size.z>3.0 and bounds.size.z<3.3,"%.2f m high, %.2f m wide" % [bounds.size.y,bounds.size.z])
    var axles: Array = engine.AXLES
    check(bounds.position.x==engine.COUPLERS.y and bounds.end.x==engine.COUPLERS.x,"the couplers are the two ends of it")
    check(axles.size()==10 and axles[0]==0.0 and absf(axles[0]-axles[5]-9.75)<0.01,"one leading axle and five driving ones within 9.75 m, four under the tender")
    for i in 10:
        var radius: float = 0.45 if i==0 else (0.75 if i<6 else 0.525)
        for side: float in [-1.0,1.0]:
            var low := INF
            var reach := Vector2(INF,-INF)
            for p in points:
                if absf(p.z-side*0.855)>0.002 or Vector2(p.x-axles[i],p.y-radius).length()>radius+0.01: continue
                low = minf(low,p.y)
                reach = Vector2(minf(reach.x,p.x),maxf(reach.y,p.x))
            check(absf(low)<0.02 and absf(reach.y-reach.x-2.0*radius)<0.05,"axle %d, side %+d: a wheel of %.2f m stands on the rail (%.3f m over it)" % [i,side,reach.y-reach.x,low])

func _on_the_rails() -> void:
    var here: Array[AABB] = course.rails
    check(here.size()==110 and course.sleepers.size()==55,"%d pieces of rail, %d sleepers" % [here.size(),course.sleepers.size()])
    var inner := 0.0
    var top := -INF
    var flat := INF
    for rail in here:
        inner = maxf(inner,absf(minf(absf(rail.position.z-TRACK_Z),absf(rail.end.z-TRACK_Z))-GAUGE*0.5))
        top = maxf(top,rail.end.y)
        flat = minf(flat,rail.end.y)
    check(inner<0.01,"the rails are %.2f m apart along the whole track, to %.3f m" % [GAUGE,inner])
    check(course.sleepers.all(func(one: AABB) -> bool: return absf(one.size.z-2.7)<0.01),"the sleepers are 2.7 m long")
    check(absf(engine.global_position.y-top)<0.005 and top-flat<0.01 and absf(engine.global_position.z-TRACK_Z)<0.001,
        "the engine stands on them: its origin is %.3f m over the rails" % (engine.global_position.y-top))
    check(engine.global_basis.is_equal_approx(Basis.IDENTITY),"it looks along the track to +x")
    var span := Vector2(INF,-INF)
    for rail in here: span = Vector2(minf(span.x,rail.position.x),maxf(span.y,rail.end.x))
    var bounds := engine.global_transform*near.mesh.get_aabb()
    check(bounds.position.x>span.x and bounds.end.x<span.y,"rails lie under all of it: %.1f .. %.1f of %.1f .. %.1f" % [bounds.position.x,bounds.end.x,span.x,span.y])

func _wagons() -> void:
    var top := engine.global_position.y
    var bad := PackedStringArray()
    for centre: Vector3 in course.wheels:
        var wheel: AABB = course.wheels[centre]
        var inner := absf(centre.z-TRACK_Z)-wheel.size.z*0.5
        if absf(wheel.position.y-top)>0.02 or inner>GAUGE*0.5 or inner+wheel.size.z<GAUGE*0.5+0.08: bad.append(str(wheel))
    check(course.wheels.size()==24 and bad.is_empty(),"the %d wheels of the three wagons stand on the rails: %s" % [course.wheels.size(),bad])
    var boxes: Array[AABB] = []
    for shape: CollisionShape3D in course.find_children("*","CollisionShape3D",true,false):
        if absf(shape.global_position.z-TRACK_Z)>0.5 or shape.global_position.x>252.0 or shape.global_position.x<200.0: continue
        boxes.append(shape.global_transform*AABB(-shape.shape.size*0.5,shape.shape.size))
    bad.clear()
    for box in boxes:
        var seen := AABB()
        for part: AABB in course.wagons:
            if box.has_point(Vector3(part.get_center().x,box.get_center().y,TRACK_Z)): seen = part if seen.size==Vector3.ZERO else seen.merge(part)
        # Under the body it reaches to the ground: nothing drives in between the wheels.
        if not seen.grow(0.005).encloses(AABB(Vector3(box.position.x,top+1.5,box.position.z),Vector3(box.size.x,box.end.y-top-1.5,box.size.z))) \
            or box.end.y<seen.end.y-0.05 or box.size.z<seen.size.z-0.2 or box.position.y>top: bad.append("%s: seen %s" % [box,seen])
    check(boxes.size()==3 and bad.is_empty(),"%d boxes stop a vehicle at the wagons, as large as what one sees: %s" % [boxes.size(),bad])

func _smoke() -> void:
    var nozzle := course.find_child("RailChimneyNozzle",true,false) as Marker3D
    var smoke := course.find_child("RailChimneySmoke",true,false) as CPUParticles3D
    check(nozzle!=null and smoke!=null and smoke.get_parent()==nozzle and smoke.amount==94,"the smoke of before, not one puff more")
    var local := engine.global_transform.affine_inverse()*nozzle.global_position
    var high := -INF
    var around := Rect2(Vector2(local.x,local.z),Vector2.ZERO)
    for p in points:
        if Vector2(p.x-local.x,p.z-local.z).length()<0.6: high = maxf(high,p.y)
    for p in points:
        if p.y>high-0.01 and Vector2(p.x-local.x,p.z-local.z).length()<0.6: around = around.expand(Vector2(p.x,p.z))
    check(absf(local.y-high)<0.05,"the smoke starts at the top of the chimney: %.3f m over it" % (local.y-high))
    check(around.get_center().distance_to(Vector2(local.x,local.z))<0.03 and around.size.x>0.6 and around.size.x<0.9,
        "and in the middle of its opening, %.2f m wide" % around.size.x)
    check(high==near.mesh.get_aabb().end.y,"the chimney is the highest point of the engine")

## Nothing of the station is in the way: the platform, the garage, the lamps, the crates, the roads, the stops.
func _room() -> void:
    var bounds := engine.global_transform*near.mesh.get_aabb()
    var hit := PackedStringArray()
    var tight := INF
    for box: AABB in course.boxes:
        if box.position.y>bounds.end.y: continue
        if bounds.intersects(box): hit.append(str(box))
        if box.end.x>bounds.position.x and box.position.x<bounds.end.x:
            tight = minf(tight,maxf(bounds.position.z-box.end.z,box.position.z-bounds.end.z))
    for part: AABB in course.wagons: # on the track itself: only the coupler of the last wagon reaches the tender
        if bounds.intersects(part) and part.end.x>252.0+0.1: hit.append(str(part))
    check(course.boxes.size()>40 and course.wagons.size()>30 and hit.is_empty(),"it touches nothing of %d parts of the station and %d on the track: %s" % [course.boxes.size(),course.wagons.size(),hit])
    check(tight>1.0,"%.2f m to the nearest, the platform" % tight)
    var road := INF
    for i in 48: road = minf(road,Layout.route_distance(Vector2(lerpf(bounds.position.x,bounds.end.x,i/47.0),bounds.position.z)))
    check(road>8.0,"%.1f m to the nearest road" % road)
    var stop := INF
    for one: Dictionary in Taxi.STOPS+Routes.STOPS.values():
        var park: Vector2 = one.park
        stop = minf(stop,Vector2(clampf(park.x,bounds.position.x,bounds.end.x),clampf(park.y,bounds.position.z,bounds.end.z)).distance_to(park))
    check(stop>10.0,"%.1f m to the nearest stop of the taxi or the bus" % stop)

## The boxes that stop a vehicle: along the whole train, and nowhere wider than what one sees.
func _hull() -> void:
    var bounds := engine.global_transform*near.mesh.get_aabb()
    var solid: Array[AABB] = []
    for shape: CollisionShape3D in course.find_children("*","CollisionShape3D",true,false):
        if not shape.shape is BoxShape3D or not shape.get_parent().is_in_group("SceneryCollision"): continue
        var size: Vector3 = shape.shape.size
        var box := shape.global_transform*AABB(-size*0.5,size)
        if absf(shape.global_position.z-TRACK_Z)<0.5 and box.end.x>bounds.position.x+0.2 and box.position.x<bounds.end.x: solid.append(box)
    check(solid.size()==engine.HULL.size() and solid.size()==7,"%d boxes stop a vehicle" % solid.size())
    var wide := PackedStringArray()
    for box in solid:
        var local := engine.global_transform.affine_inverse()*box
        var seen := Vector3.ZERO
        for p in points:
            if p.x>local.position.x-0.05 and p.x<local.end.x+0.05 and p.y<local.end.y+0.05 and p.y>local.position.y-0.05:
                seen = Vector3(0,maxf(seen.y,p.y),maxf(seen.z,absf(p.z)))
        if local.end.z>seen.z+0.03 or local.end.y>seen.y+0.06: wide.append("%s: seen %s" % [local,seen])
    check(wide.is_empty(),"none is wider or higher than the engine there: %s" % [wide])
    # Who drops onto the train lands on what one sees, not in the air over it. The slots by the couplers do not count.
    var tree := near.mesh.generate_triangle_mesh()
    var tops := PackedFloat32Array()
    var start := near.mesh.get_aabb().position.x
    for i in int(near.mesh.get_aabb().size.x*10.0):
        var seen := tree.intersect_ray(Vector3(start+i*0.1,8.0,0.0),Vector3.DOWN)
        tops.append(seen.position.y if not seen.is_empty() else -engine.RAIL_TOP)
    var air := 0.0
    var where := 0.0
    for box: AABB in engine.HULL:
        for i in range(maxi(3,ceili((box.position.x-start)*10.0)),mini(tops.size()-3,int((box.end.x-start)*10.0))):
            var seen := tops[i]
            for k in range(-3,4): seen = maxf(seen,tops[i+k])
            if box.end.y-seen>air:
                air = box.end.y-seen
                where = start+i*0.1
    check(air<0.1,"no invisible floor over the middle of the train: %.2f m at most, at %.1f" % [air,where])
    var space := course.get_world_3d().direct_space_state
    var open := PackedStringArray()
    for side: float in [-1.0,1.0]:
        for height: float in [0.35,1.0,1.8]: # a bumper, a bonnet, a roof
            var x := bounds.position.x+0.8 # the coupler is open at its sides
            while x<bounds.end.x-0.65:
                var at := Vector3(x,engine.global_position.y+height-0.16,TRACK_Z+side*8.0)
                var ray := PhysicsRayQueryParameters3D.create(at,Vector3(x,at.y,TRACK_Z))
                var hit := space.intersect_ray(ray)
                # The platform is in front on the one side.
                if hit.is_empty() or absf(hit.position.z-TRACK_Z)<0.8: open.append("%.1f %+d %.1f" % [x,side,height])
                x += 0.5
    check(open.is_empty(),"no gap along either side: %s" % [open])

func _in_the_game() -> void:
    var game: Node3D = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    await ticks(20)
    course = game.course
    engine = course.find_child("SteamEngine",true,false)
    near = engine.get_node("near")
    var glow: MeshInstance3D = engine.get_node("glow")
    var lamp := glow.get_active_material(0) as StandardMaterial3D
    check(not glow.visible,"by day no lamp is lit")
    # A lit material with flags of its own stops a weak phone for two seconds: the van has both kinds at the start.
    var known := {}
    for part: MeshInstance3D in game.body_art.find_children("*","MeshInstance3D",true,false)+game.lamps.find_children("*","MeshInstance3D",true,false):
        for i in part.mesh.get_surface_count() if part.mesh!=null else 0:
            if part.get_active_material(i)!=null: known[ShaderWarmup._shader_of(part.get_active_material(i))] = true
    check(known.has(ShaderWarmup._shader_of(near.get_active_material(0))) and known.has(ShaderWarmup._shader_of(engine.get_node("far").get_active_material(0))),
        "the engine needs no shader of its own: the cabin of the van has it")
    check(known.has(ShaderWarmup._shader_of(lamp)),"nor do its lamps: those of the van have it")
    check(engine.find_children("*","Light3D",true,false).is_empty(),"its lamps light nothing around them")
    _shade(game.find_children("*","DirectionalLight3D",true,false)[0].global_basis.z)
    _glass(glow)
    game.day_night.toggle()
    game.day_night.advance(0.2,0.0)
    var dusk := lamp.emission_energy_multiplier
    game.day_night.advance(2.0,0.0)
    check(glow.visible and lamp.emission_enabled and lamp.emission_energy_multiplier>1.0 and dusk<lamp.emission_energy_multiplier,
        "at night the headlamp and the windows glow: %.2f, in the dusk %.2f" % [lamp.emission_energy_multiplier,dusk])
    game.day_night.toggle()
    game.day_night.advance(2.0,0.0)
    check(not glow.visible,"and go out in the morning")
    await _run_into(game,"the running gear",268.0)
    await _run_into(game,"the tender",257.0)

## Straight into the side of the train at some 25 km/h, full throttle for a second more, then back out.
func _run_into(game: Node3D, what: String, x: float) -> void:
    var van: RigidBody3D = game.car
    game._teleport(Vector3(x,course.sample(x,651.0)+0.62,651.0),0.0)
    await ticks(40)
    var rest: float = van.global_position.y
    van.linear_velocity = Vector3(0,0,-7.0)
    Input.action_press("Throttle")
    var top := rest
    var closest := INF
    for i in 260:
        await physics_frame
        top = maxf(top,van.global_position.y)
        closest = minf(closest,van.global_position.z)
    Input.action_release("Throttle")
    check(closest>TRACK_Z+1.6+1.5 and closest<TRACK_Z+1.6+3.4,"%s stops the van: it comes to %.2f m of the axis" % [what,closest-TRACK_Z])
    check(top-rest<0.45 and van.global_basis.y.y>0.9,"and does not lift it: %.2f m" % (top-rest))
    Input.action_press("drive_backward")
    for i in 420: await physics_frame
    Input.action_release("drive_backward")
    check(van.global_position.z>closest+2.0,"it backs away by itself: %.1f m" % (van.global_position.z-closest))

## The coarse mesh throws the shadow of the near one. Where it sticks out, it shades a side that lies in the sun.
func _shade(sun: Vector3) -> void:
    var own := _casters(near.mesh,sun)
    var coarse := _casters((engine.get_node("shade") as MeshInstance3D).mesh,sun)
    var faces := near.mesh.get_faces()
    var rng := RandomNumberGenerator.new()
    rng.seed = 27
    var lit := {"boiler":0,"running gear":0,"cab":0,"tender":0}
    var wrong := lit.duplicate()
    for i in range(0,faces.size(),3):
        var a := faces[i]
        var u := faces[i+1]-a
        var v := faces[i+2]-a
        var normal := v.cross(u) # the front of a face goes round clockwise
        var area := normal.length()*0.5
        if area<1e-6 or normal.dot(sun)<0.16*area: continue
        for k in maxi(1,int(area*120.0)):
            var s := rng.randf()
            var t := rng.randf()
            if s+t>1.0:
                s = 1.0-s
                t = 1.0-t
            var at := a+u*s+v*t+normal.normalized()*0.01
            if not own.intersect_ray(at,sun).is_empty(): continue
            var part := "tender" if at.x<-12.95 else ("cab" if at.x<-10.45 else ("boiler" if at.y>2.97 else ("running gear" if at.y<1.55 else "")))
            if part.is_empty(): continue
            lit[part] += 1
            wrong[part] += int(not coarse.intersect_ray(at,sun).is_empty())
    for part: String in lit:
        check(lit[part]>200 and wrong[part]<0.04*lit[part],"%s: %.1f %% of its sunny side lies in a shadow that nothing throws" % [part,100.0*wrong[part]/maxi(lit[part],1)])

## Only the faces that look to the sun are drawn into its shadow.
func _casters(mesh: Mesh, sun: Vector3) -> TriangleMesh:
    var faces := mesh.get_faces()
    var kept := PackedVector3Array()
    for i in range(0,faces.size(),3):
        if (faces[i+2]-faces[i]).cross(faces[i+1]-faces[i]).dot(sun)>0.0: kept.append_array(faces.slice(i,i+3))
    var tree := TriangleMesh.new()
    tree.create_from_faces(kept)
    return tree

## 24 bits of depth tell 3 cm apart up to 130 m from the cabin of the van (its camera starts at 3.5 cm); 6 mm only to 60.
func _glass(glow: MeshInstance3D) -> void:
    for what in ["near","far"]:
        var tree := (engine.get_node(what) as MeshInstance3D).mesh.generate_triangle_mesh()
        var faces := glow.mesh.get_faces()
        var least := INF
        var most := 0.0
        for i in range(0,faces.size(),3):
            var normal := (faces[i+2]-faces[i]).cross(faces[i+1]-faces[i]).normalized()
            var at := (faces[i]+faces[i+1]+faces[i+2])/3.0
            var hit := tree.intersect_ray(at,-normal)
            var gap: float = at.distance_to(hit.position) if not hit.is_empty() else INF
            least = minf(least,gap)
            most = maxf(most,gap)
        check(least>0.025 and most<0.06,"%s: the lamps and the lit windows lie %.3f .. %.3f m before the glass" % [what,least,most])
