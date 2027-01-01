extends SceneTree
## Live axles of the stock van: they exist on the driven van and on every parked one, the beam
## ends stay on the wheel hubs when a wheel is pushed up, the front beam does not turn with the
## steering, the axles are gone while the wheels are folded in flight and back after the landing,
## and the whole thing is two meshes. Run with --fixed-fps 120.
const AxleArt = preload("res://axle_art.gd")
const CyberFlight = preload("res://cyber_flight.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const NEAR := 0.03 # metres between a beam end and its hub
# The transfer case in the body model, in body coordinates.
const CASE := AABB(Vector3(0.05,-0.09,-0.26),Vector3(0.24,0.25,0.42))
var game: Node3D
var car: Vehicle
var axles: AxleArt
var rocks: Array[Node3D] = []
var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

## The left and right wheel of axle `index` (0 front, 1 rear) of the stock van.
func pair(index: int) -> Array[Wheel]:
    return [axles.left[index],axles.right[index]]

## Largest distance between a beam end and the centre of its wheel, in metres.
func gap(index: int) -> float:
    var beam := axles.beams[index]
    var wheels := pair(index)
    return maxf((beam.global_transform*Vector3(-AxleArt.HUB,0,0)).distance_to(wheels[0].wheel_node.global_position),
        (beam.global_transform*Vector3(AxleArt.HUB,0,0)).distance_to(wheels[1].wheel_node.global_position))

## The far end of the propeller shaft of axle `index`, in body coordinates.
func shaft_end(index: int) -> Vector3:
    var way := 1.0 if index==0 else -1.0
    return axles.beams[index].transform*Vector3(AxleArt.DIFF_X,0,way*AxleArt.SHAFT[index])

## Direction of the beam in car coordinates.
func heading(index: int) -> Vector3:
    return (car.global_basis.inverse()*axles.beams[index].global_basis).x.normalized()

func shown() -> int:
    var count := 0
    for beam in axles.beams:
        count += int(beam.is_visible_in_tree())
    return count

## Triangles of the body mesh, on surfaces of `material`, that lie inside `box` whole.
## Without a material: of all surfaces.
func triangles_in(mesh: Mesh, material: String, box: AABB) -> int:
    var found := 0
    for surface in mesh.get_surface_count():
        if material != "" and mesh.surface_get_material(surface).resource_name != material:
            continue
        var arrays := mesh.surface_get_arrays(surface)
        var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
        for t in range(0,order.size(),3):
            if box.has_point(points[order[t]]) and box.has_point(points[order[t+1]]) and box.has_point(points[order[t+2]]):
                found += 1
    return found

func _probe() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    await ticks(100)
    car = game.car
    axles = game.axles
    check(is_instance_valid(axles) and game.body_art.is_ancestor_of(axles),"the driven van has axles on its body skin")
    if not is_instance_valid(axles):
        quit(1)
        return
    _budget()
    _body_model()
    _parked()
    await _flat()
    await _bump()
    await _steering()
    await _flight()
    await _other_vehicle()
    quit(int(failures != 0))

## Two beams, one surface each, nothing else: two draw calls. No lights.
func _budget() -> void:
    var meshes := axles.find_children("*","GeometryInstance3D",true,false)
    var surfaces := 0
    for beam in axles.beams:
        surfaces += beam.mesh.get_surface_count()
    check(axles.beams.size()==2 and meshes.size()==2 and surfaces==2,"two meshes and two surfaces for both axles (%d, %d)" % [meshes.size(),surfaces])
    check(axles.find_children("*","Light3D",true,false).is_empty(),"no lights")
    check(axles.beams[0].mesh==AxleArt.mesh(0) and axles.beams[1].mesh==AxleArt.mesh(1) and AxleArt.mesh(0)!=AxleArt.mesh(1),"the meshes are built once and shared")
    var triangles := 0
    for i in 2:
        triangles += AxleArt.mesh(i).surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3
    check(triangles<2400,"both axles are light: %d triangles" % triangles)
    var front := AxleArt.mesh(0).get_aabb()
    var across := 2.0*(AxleArt.DIFF_RADIUS+AxleArt.SEAM)
    check(front.size.x>2.0*AxleArt.BEAM-0.01 and front.size.x<2.0*AxleArt.HUB and absf(front.size.y-across)<0.01 and across>=0.30 and across<=0.34,"the axle is %.2f m long, the housing %.2f m across" % [front.size.x,front.size.y])
    check(AxleArt.TUBE*2.0>=0.09 and AxleArt.TUBE*2.0<=0.10,"the beam tube is %.3f m thick" % (AxleArt.TUBE*2.0))
    check(AxleArt.DIFF_X>0.1 and AxleArt.PINS[0].x>0.1 and AxleArt.PINS[1].x>0.1,"both housings are right of the centre (x %.2f)" % AxleArt.DIFF_X)
    var coat := axles.beams[0].get_surface_override_material(0)
    if MobileQuality.wanted():
        # The coat is a second draw pass on each beam: the phone goes without it and without shadows.
        game.grime.set_grime(0.6)
        var plain := axles.beams[0].get_active_material(0).next_pass==null
        game.grime.set_grime(0.0)
        check(coat==null and plain,"the phone keeps the axles at one draw pass each: no mud coat")
        check(axles.beams[0].cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and axles.beams[1].cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"the phone axles cast no shadow")
        return
    game.grime.set_grime(0.6)
    var muddy := coat!=null and coat.next_pass!=null
    game.grime.set_grime(0.0)
    check(muddy and coat.next_pass==null,"the axles take the mud coat of the body and lose it when clean")

## The fixed beams, the old differential lumps and the single shaft are out of the body model;
## its transfer case stands where the new shafts end.
func _body_model() -> void:
    var mesh := (game.body_art.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D).mesh
    var old := 0
    for z: float in [-AxleArt.AXLE_Z,AxleArt.AXLE_Z]:
        old += triangles_in(mesh,"",AABB(Vector3(-0.63,-0.06,z-0.06),Vector3(1.26,0.12,0.12)))
        old += triangles_in(mesh,"",AABB(Vector3(-0.07,-0.11,z-0.11),Vector3(0.20,0.22,0.22)))
    for z: Vector2 in [Vector2(-0.9,-0.27),Vector2(0.17,1.1)]: # before and behind the transfer case
        old += triangles_in(mesh,"",AABB(Vector3(-0.02,-0.08,z.x),Vector3(0.36,0.12,z.y-z.x)))
    check(old==0,"the body model has no fixed axles and shaft left (%d triangles)" % old)
    check(triangles_in(mesh,"underside",CASE.grow(0.01))>100,"the body model carries the transfer case")
    check(CASE.has_point(AxleArt.PINS[0]) and CASE.has_point(AxleArt.PINS[1]),"both shafts aim inside the transfer case")

## Six vans in the garages and the one in the mountain hangar: fixed axles at their wheel height.
func _parked() -> void:
    var skins: Array[Node3D] = []
    var wheel_y: Array[float] = []
    for slot: Dictionary in game.garage.slot_vis:
        skins.append(slot.art)
        wheel_y.append((slot.wheels[0] as Node3D).position.y)
    skins.append(game.mountain_fleet.stock_art)
    wheel_y.append(game.mountain_fleet.stock_wheels[0].position.y)
    var good := 0
    for i in skins.size():
        var parked := skins[i].get_node_or_null("Axles") as AxleArt
        if parked==null or parked.beams.size()!=2 or parked.is_processing():
            continue
        var level := true
        for k in 2:
            var beam := parked.beams[k]
            var z := -AxleArt.AXLE_Z if k==0 else AxleArt.AXLE_Z
            level = level and beam.visible and beam.position.distance_to(Vector3(0,wheel_y[i],z))<0.001 and beam.basis.x.distance_to(Vector3.RIGHT)<0.001
            level = level and beam.mesh==AxleArt.mesh(k) and beam.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        good += int(level)
    check(skins.size()==7 and good==7,"all 7 parked vans have fixed axles at wheel height, without shadows (%d)" % good)

func _flat() -> void:
    game._teleport(Vector3(-362.0,game.course.sample(-362.0,-117.0)+0.63,-117.0),0.0)
    await ticks(240)
    check(shown()==2 and gap(0)<NEAR and gap(1)<NEAR,"flat ground: beam ends on the hubs (%.3f, %.3f m)" % [gap(0),gap(1)])
    check(absf(heading(0).y)<0.01 and absf(heading(1).y)<0.01,"flat ground: both beams are level")
    check(CASE.has_point(shaft_end(0)) and CASE.has_point(shaft_end(1)),"the shafts end inside the transfer case")
    var hub := axles.left[0].wheel_node.position.y
    check(absf(axles.beams[0].position.y-hub)<0.005,"the front beam sits at hub height (%.3f)" % hub)

## A rock under one wheel of an axle, `height` m above the ground.
func rock_under(wheel: Wheel, height: float) -> void:
    var rock := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(0.7,height*2.0,0.8)
    shape.shape = box
    rock.add_child(shape)
    root.add_child(rock)
    rocks.append(rock)
    var at := wheel.global_position
    rock.global_position = Vector3(at.x,car.global_position.y-0.62,at.z)

## The front left wheel on a rock, the other three on the ground.
func _bump() -> void:
    rock_under(axles.left[0],0.28)
    car.global_position.y += 0.3
    PhysicsServer3D.body_set_state(car.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,car.global_transform)
    var worst := 0.0
    for i in 360:
        await physics_frame
        worst = maxf(worst,maxf(gap(0),gap(1)))
    var front := pair(0)
    var rear := pair(1)
    var rise := front[0].wheel_node.global_position.y-front[1].wheel_node.global_position.y
    var lean: float = axles.beams[0].global_basis.x.normalized().y
    check(rise>0.1 and absf(lean+rise/(2.0*AxleArt.HUB))<0.01,"the front left wheel stands %.2f m higher than the right one, the beam leans by %.3f" % [rise,lean])
    check(gap(0)<NEAR and gap(1)<NEAR and worst<NEAR,"one wheel up: beam ends stay on the hubs (%.3f, %.3f m, worst while settling %.3f)" % [gap(0),gap(1),worst])
    check(heading(0).y<-0.03 and absf(heading(0).y-(front[1].wheel_node.position.y-front[0].wheel_node.position.y)/(2.0*AxleArt.HUB))<0.01,"the front beam tilts with the wheels (%.3f)" % heading(0).y)
    var twist := (rear[1].wheel_node.position.y-rear[0].wheel_node.position.y)/(2.0*AxleArt.HUB)
    check(absf(heading(1).y-twist)<0.01 and heading(1).y-heading(0).y>0.04,"the rear beam follows its own wheels (%.3f)" % heading(1).y)
    check(CASE.has_point(shaft_end(0)) and CASE.has_point(shaft_end(1)),"tilted: the shafts still end inside the transfer case")
    var middle := (front[0].wheel_node.global_position+front[1].wheel_node.global_position)*0.5
    check(axles.beams[0].global_position.distance_to(middle)<0.005,"the middle of the beam is between the hubs")

func _steering() -> void:
    var before := heading(0)
    Input.action_press("Steer Left")
    await ticks(90)
    var turned: float = absf(axles.left[0].rotation.y)
    var after := heading(0)
    Input.action_release("Steer Left")
    await ticks(60)
    check(turned>0.3,"the front wheels are turned (%.2f rad)" % turned)
    check(absf(before.z)<0.001 and absf(after.z)<0.001,"the front beam does not turn with the steering (yaw %.4f rad)" % atan2(after.z,after.x))

func _flight() -> void:
    for rock in rocks:
        rock.queue_free()
    game._teleport(Vector3(-362.0,game.course.sample(-362.0,-117.0)+0.63,-117.0),0.0)
    await ticks(200)
    Input.action_press("toggle_flight")
    await ticks(2)
    Input.action_release("toggle_flight")
    var flight: CyberFlight = game.flight
    var steps := 0.0 # largest change of the beam scale in one tick
    var last := 1.0
    var seen_folded := 0
    var shown_folded := 0
    var shown_lit := 0
    for i in 420:
        await physics_frame
        var size := axles.beams[0].scale.x if axles.beams[0].visible else 0.0
        steps = maxf(steps,absf(size-last))
        last = size
        if flight.gear_tuck>=CyberFlight.FOLDED:
            seen_folded += 1
            shown_folded += shown()
        if flight.ignition()>0.0:
            shown_lit += shown()
    check(flight.active and seen_folded>100,"take-off: the wheels fold")
    check(shown_folded==0 and shown_lit==0,"no axle is drawn while the wheels lie flat or the thrusters burn")
    check(steps<0.06,"the axles draw in smoothly (largest step %.3f)" % steps)
    Input.action_press("Steer Left")
    await ticks(180)
    var bank: float = absf(flight.flight_roll)
    var banked_shown := shown()
    Input.action_release("Steer Left")
    check(bank>0.05 and banked_shown==0,"banked flight (%.2f rad): still no axles" % bank)
    await ticks(120)
    Input.action_press("toggle_flight")
    await ticks(2)
    Input.action_release("toggle_flight")
    steps = 0.0
    last = 0.0
    var upright_shown := true
    var landed := false
    for i in 2400:
        await physics_frame
        if not flight.active:
            landed = true
            break
        var size := axles.beams[0].scale.x if axles.beams[0].visible else 0.0
        steps = maxf(steps,absf(size-last))
        last = size
        if flight.gear_tuck<=0.02 and flight.landing:
            upright_shown = upright_shown and shown()==2 and size>0.99 and gap(0)<NEAR and gap(1)<NEAR
    check(landed,"automatic landing")
    check(upright_shown and steps<0.06,"landing: the axles are back on the hubs before the wheels touch down (largest step %.3f)" % steps)
    await ticks(240)
    check(shown()==2 and axles.beams[0].scale.is_equal_approx(Vector3.ONE) and gap(0)<NEAR and gap(1)<NEAR,"after the landing: beam ends on the hubs (%.3f, %.3f m)" % [gap(0),gap(1)])
    # A swap or an evacuation can end a flight at once.
    flight.start()
    await ticks(360)
    var hidden := shown()==0
    game._teleport(Vector3(-362.0,game.course.sample(-362.0,-117.0)+0.63,-117.0),0.0)
    await ticks(120)
    check(hidden and shown()==2 and gap(0)<NEAR and gap(1)<NEAR,"a flight cut short by an evacuation: axles back at once")

## The 8×8 shells have their own chassis: the stock axles go with the stock body.
func _other_vehicle() -> void:
    game._set_eight_variant(0)
    await ticks(120)
    check(shown()==0,"8×8: the stock axles are hidden with the stock body")
    game._set_eight_variant(-1)
    await ticks(240)
    check(shown()==2 and gap(0)<NEAR and gap(1)<NEAR,"back on the stock van: axles on the hubs")
