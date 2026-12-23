extends SceneTree
## «Затерянный храм» and the megalodon dig: the stone door opens from the pressure plates, the van drives
## through the pyramid both ways and through the skeleton with the real pedals. Run with --fixed-fps 120.
const Site = preload("res://lost_temple_layout.gd")
const Routes = preload("res://bus_routes.gd")
const Hauls = preload("res://haul_routes.gd")
var game: Node3D
var car: Vehicle
var temple: Node3D
var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func release() -> void:
    for action in ["Throttle","Brakes","Steer Left","Steer Right"]:
        Input.action_release(action)

func put(x: float, z: float, forward: float) -> void:
    game._teleport(Vector3(x,game.course.sample(x,z)+0.75,z),PI if forward>0.0 else 0.0)
    await ticks(120)

## Holds the line x = `axis` like a driver: aims 5 m ahead and keeps about 4 m/s.
func hold(axis: float, forward: float) -> void:
    var way := Vector2(axis-car.global_position.x,forward*5.0)
    var nose := -car.global_basis.z
    var adjust := wrapf(atan2(way.x,way.y)-atan2(nose.x,nose.z),-PI,PI)
    release()
    if absf(adjust) > 0.01:
        Input.action_press("Steer Left" if adjust>0.0 else "Steer Right",clampf(absf(adjust)*4.0,0.0,1.0))
    if car.linear_velocity.length() < 4.0:
        Input.action_press("Throttle",0.5)

## Drives along x = `axis` until the van passes `to_z`.
func drive(axis: float, to_z: float, forward: float, limit := 4000) -> Dictionary:
    var lean := 1.0
    var drift := 0.0
    var passed := false
    for i in limit:
        hold(axis,forward)
        await physics_frame
        lean = minf(lean,car.global_basis.y.dot(Vector3.UP))
        drift = maxf(drift,absf(car.global_position.x-axis))
        if (car.global_position.z-to_z)*forward > 0.0:
            passed = true
            break
    release()
    Input.action_press("Brakes")
    await ticks(200)
    release()
    return {"passed":passed,"lean":lean,"drift":drift,"wheels":car.get_wheel_contact_count()}

## Drives to `goal` like a driver who keeps the speed near `pace` with the brake.
func ride(from: Vector3, yaw: float, goal: Vector2, pace: float, limit: int) -> Dictionary:
    game._teleport(from,yaw)
    await ticks(150)
    var out := {"reached":false,"lean":1.0,"fastest":0.0,"airborne":0,"highest":-INF,"end":Vector3.ZERO}
    for i in limit:
        var way := goal-Vector2(car.global_position.x,car.global_position.z)
        var nose := -car.global_basis.z
        var adjust := wrapf(atan2(way.x,way.y)-atan2(nose.x,nose.z),-PI,PI)
        var speed := car.linear_velocity.length()
        release()
        if absf(adjust) > 0.01:
            Input.action_press("Steer Left" if adjust>0.0 else "Steer Right",clampf(absf(adjust)*4.0,0.0,1.0))
        if speed < pace:
            Input.action_press("Throttle",0.6)
        elif speed > pace+1.0:
            Input.action_press("Brakes",clampf((speed-pace)*0.5,0.2,1.0))
        await physics_frame
        out.lean = minf(out.lean,car.global_basis.y.dot(Vector3.UP))
        out.fastest = maxf(out.fastest,car.linear_velocity.length())
        out.airborne += int(car.get_wheel_contact_count() == 0)
        out.highest = maxf(out.highest,car.global_position.y)
        if way.length() < 2.5:
            out.reached = true
            break
    release()
    Input.action_press("Brakes")
    await ticks(240)
    release()
    out.end = car.global_position
    return out

## True when nothing solid stands between the north corridor and the tomb.
func doorway_free() -> bool:
    var o: Vector3 = Site.origin()
    var query := PhysicsRayQueryParameters3D.create(o+Vector3(0,1.2,Site.DOOR_Z+4.0),o+Vector3(0,1.2,Site.DOOR_Z-4.0),1)
    return game.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func level_under(p: Vector2) -> float:
    var query := PhysicsRayQueryParameters3D.create(Vector3(p.x,90.0,p.y),Vector3(p.x,-20.0,p.y),1)
    var hit := game.get_world_3d().direct_space_state.intersect_ray(query)
    return hit["position"].y if not hit.is_empty() else -INF

func _probe() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    await ticks(60)
    game._show_map(false)
    var course: Node3D = game.course
    temple = course.get_node_or_null("LostTemple")
    if temple == null:
        check(false,"the temple is built with the course")
        quit(1)
        return
    var c: Vector2 = Site.CENTER
    var ids: Array = course.exploration_places().map(func(site: Dictionary) -> String: return site["id"])
    check(ids.has("temple") and ids.has("megalodon") and ids.size() == 15,"the temple and the dig are two new places on the map: %d places" % ids.size())
    var roads: Array = course.map_paths()
    check(roads.any(func(road: PackedVector2Array) -> bool: return road[0] == Vector2(95,-286)),"the map shows the branch from the ring road")
    check(absf(course.sample(c.x,c.y)-Site.LEVEL) < 0.01 and absf(course.sample(Site.DIG.x,Site.DIG.y)-Site.LEVEL) < 0.01
        and absf(course.sample(c.x,c.y+Site.HALF+10.0)-Site.LEVEL) < 0.01,"the ground under the temple and the dig is level")
    check(absf(course.LOOP_CENTER.y-course.LOOP_RADII.y*sqrt(1.0-pow(95.0/course.LOOP_RADII.x,2.0))+286.0) < 1.0,"the branch starts on the ring road")
    var far := true
    for stop: Dictionary in Routes.STOPS.values():
        far = far and not Site.SITE.grow(30.0).has_point(stop["park"])
    for route: Dictionary in Hauls.TRAILER_ROUTES:
        far = far and not Site.SITE.grow(30.0).has_point(route["center"])
    check(far,"no bus stop and no haul zone lies on the site")
    var clutter := 0
    for at: Vector2 in course.scatter_spots:
        clutter += int(Site.SITE.has_point(at) or Site.branch_distance(at) < 6.0)
    check(course.scatter_spots.size() > 2000 and clutter == 0,"no trees and no stones stand on the site or on its roads (%d of %d)" % [clutter,course.scatter_spots.size()])
    check(temple.lights.size() <= 3,"the torches are lit by no more than three real lights")
    # The door is shut until a plate is pressed.
    check(temple.door_open == 0.0 and not doorway_free(),"the stone door is shut at first")
    check(absf(temple._weights[0].position.y-temple.WEIGHT_HIGH) < 0.01 and temple._chains[0].scale.y < 1.0,"its counterweights hang under the vault")
    var parts := 0
    var draws := 0
    for batch in temple.get_children():
        var multi := batch as MultiMeshInstance3D
        if multi != null:
            parts += multi.multimesh.instance_count
            draws += 1
    check(parts > 3000 and parts < 9000 and draws < 50,"the detail is drawn in a few batches (%d parts in %d batches)" % [parts,draws])
    check(temple.has_node("Archaeologist") and temple.has_node("Cleaner") and temple.has_node("GoldShark") and Site.TIERS == 8,"the sharks of the dig and the gold shark are in place")
    await put(c.x,c.y+Site.HALF+9.0,-1.0)
    check(game.flight.can_start(),"before the portal the van may take off")
    var waited := 0
    Input.action_press("Throttle",0.5)
    while not temple.plate_down[0] and waited < 1500:
        hold(c.x,-1.0)
        await physics_frame
        waited += 1
    check(temple.plate_down[0] and temple.openings == 1 and temple.door_target == 1.0,"a wheel on the north plate starts the door")
    check(temple.get_node("StoneGrind").playing,"the stone grinds while the door moves")
    var through: Dictionary = await drive(c.x,c.y+1.0,-1.0)
    check(through.passed and temple.door_open == 1.0 and doorway_free(),"the door is fully raised and the van is in the tomb")
    check(absf(temple._weights[1].position.y-temple.WEIGHT_LOW) < 0.01 and temple._chains[1].scale.y > 3.0,"the counterweights have sunk on their chains")
    check(through.lean > 0.97 and through.drift < 1.0 and through.wheels == 4,"it drove in straight and level")
    check(temple.plate_down[1],"the van stands on the plate in the tomb")
    check(not game.flight.can_start(),"under the stone vault the van cannot take off")
    var eye: Vector3 = game.chase.global_position
    check(eye.y < Site.FLOOR_TOP+Site.TUNNEL_HEIGHT-0.4 and absf(eye.x-c.x) < Site.TUNNEL_HALF,"the camera stays under the ceiling of the passage (%.1f m above the floor)" % (eye.y-Site.FLOOR_TOP))
    game.camera_mode = 1
    await ticks(200)
    eye = game.chase.global_position
    check(eye.y < Site.FLOOR_TOP+Site.TUNNEL_HEIGHT-0.4,"the high camera too (%.1f m)" % (eye.y-Site.FLOOR_TOP))
    game.camera_mode = 0
    var out: Dictionary = await drive(c.x,c.y-Site.HALF-8.0,-1.0)
    check(out.passed and out.lean > 0.97 and out.wheels == 4,"the van leaves by the south portal")
    await ticks(int((Site.DOOR_TIME+2.5)*120.0))
    check(temple.door_open == 0.0 and not doorway_free() and temple.openings == 1,"the door has come down behind the van")
    # Back from the south: the plate in the tomb opens the door.
    await put(c.x,c.y-Site.HALF-9.0,1.0)
    var back: Dictionary = await drive(c.x,c.y+Site.HALF+8.0,1.0)
    check(back.passed and temple.openings == 2 and back.lean > 0.97 and back.wheels == 4,"from the south the plate in the tomb opens the door and the van drives out to the north")
    await ticks(int((Site.DOOR_TIME+2.5)*120.0))
    check(temple.door_open == 0.0,"the door is shut again")
    # A vehicle in the doorway keeps the door up.
    game._teleport(Vector3(c.x,Site.FLOOR_TOP+0.75,c.y+Site.PLATE_NORTH_Z),0.0)
    await ticks(int((Site.DOOR_TIME+0.5)*120.0))
    game._teleport(Vector3(c.x,Site.FLOOR_TOP+0.75,c.y+Site.DOOR_Z),0.0)
    await ticks(120)
    var held: float = temple.door_open
    game._teleport(Vector3(c.x,game.course.sample(c.x,c.y+60.0)+0.75,c.y+60.0),0.0)
    await ticks(int((Site.DOOR_TIME+2.5)*120.0))
    check(held == 1.0 and temple.door_open == 0.0,"the door waits while the van stands under it and shuts when it has gone")
    # The big 8x8 fits too: plate, door, tomb and out.
    var before: int = temple.openings
    game._set_eight_variant(0)
    await put(c.x,c.y+Site.HALF+9.0,-1.0)
    var big: Dictionary = await drive(c.x,c.y-Site.HALF-8.0,-1.0)
    check(big.passed and temple.openings == before+1 and big.lean > 0.97 and big.drift < 1.0,"the 8x8 opens the door and drives through (lean %.3f, drift %.2f)" % [big.lean,big.drift])
    game._set_eight_variant(-1)
    await ticks(int((Site.DOOR_TIME+2.5)*120.0))
    check(temple.door_open == 0.0,"and the door shuts behind it")
    # The top is a flat place to land on: the van takes off from it and comes back down on its wheels.
    var top: float = Site.FLOOR_TOP+Site.top_y()
    game._teleport(Vector3(c.x,top+0.8,c.y+1.0),0.0)
    await ticks(200)
    check(absf(car.global_position.y-top-0.5) < 0.15 and car.get_wheel_contact_count() == 4 and game.flight.can_start(),"the van stands on the top of the pyramid, 16 m up, and may take off")
    Input.action_press("toggle_flight")
    await ticks(2)
    Input.action_release("toggle_flight")
    await ticks(400)
    var flew: bool = game.flight.active and game.flight.altitude() > 1.5
    Input.action_press("toggle_flight")
    await ticks(2)
    Input.action_release("toggle_flight")
    for frame in 1200:
        await physics_frame
        if not game.flight.active:
            break
    await ticks(150)
    check(flew and not game.flight.active and absf(car.global_position.y-top-0.5) < 0.15 and car.get_wheel_contact_count() == 4,"it takes off from the top and lands back on it")
    var pad := Vector2(Site.tier_half(Site.TIERS-1),Site.tier_half(Site.TIERS-1))
    check(pad.x*2.0 > 15.0 and absf(level_under(c+Vector2(5.5,6.0))-top) < 0.1 and absf(level_under(c+Vector2(-5.5,-3.5))-top) < 0.1,"the pad is %.1f m across and level" % (pad.x*2.0))
    # Down the east and the west stairways with the brake: the wheels stay on the stone and the brakes hold the van.
    for way: float in [1.0,-1.0]:
        var down: Dictionary = await ride(Vector3(c.x-way*2.0,top+0.8,c.y),-way*PI*0.5,Vector2(c.x+way*(Site.stair_foot()+7.0),c.y),3.0,7000)
        check(down.reached and down.airborne == 0 and down.lean > 0.8 and down.fastest < 7.5 and absf(down.end.z-c.y) < 1.0 and down.end.y < Site.FLOOR_TOP+1.0,
            "the van drives down the %s stairway (fastest %.1f m/s, lean %.2f)" % ["east" if way > 0.0 else "west",down.fastest,down.lean])
    var smooth := true
    var line: PackedVector2Array = Site.stair_line()
    for i in range(1,line.size()-1):
        var upper := (line[i]-line[i-1]).angle()
        var lower := (line[i+1]-line[i]).angle()
        smooth = smooth and absf(angle_difference(upper,lower)) < deg_to_rad(11.0)
    check(smooth and Site.STAIR_SLOPE <= 30.0,"a stairway is no steeper than %.0f degrees and bends by less than 11 degrees at a time" % Site.STAIR_SLOPE)
    # The spoil heaps of the dig are soft ground to drive over, not walls.
    var heap := Vector2(Site.DIG.x-10.4,Site.DIG.y+15.0)
    var over: Dictionary = await ride(Vector3(heap.x-9.6,Site.LEVEL+0.8,heap.y),-PI*0.5,Vector2(heap.x+5.4,heap.y),4.0,3000)
    check(over.reached and over.highest > Site.LEVEL+0.85 and over.lean > 0.85,"the van drives over a spoil heap (%.2f m up, lean %.2f)" % [over.highest-Site.LEVEL-0.42,over.lean])
    check(temple.get_node("Spoil").is_in_group("Dirt") and temple.get_node("Spoil").get_child_count() >= 20,"the heaps are dirt under the wheels")
    # The sharks of the dig look at a van that comes near and go back to work when it has left.
    var looks := true
    var names := ""
    for title: String in ["Archaeologist","Cleaner"]:
        var digger := temple.get_node(title) as Node3D
        var rest: Vector3 = -digger.global_basis.z
        var from: Vector3 = digger.global_position+Vector3(-9.0,0,-7.0)
        game._teleport(Vector3(from.x,Site.LEVEL+0.8,from.z),0.0)
        await ticks(360)
        var to: Vector3 = (car.global_position-digger.global_position).normalized()
        var seen := (-digger.global_basis.z).normalized().dot(to)
        game._teleport(Vector3(c.x,game.course.sample(c.x,c.y+60.0)+0.8,c.y+60.0),0.0)
        await ticks(480)
        var back_again := (-digger.global_basis.z).normalized().dot(rest.normalized())
        looks = looks and seen > 0.97 and back_again > 0.97
        names += "%s %.2f/%.2f " % [title,seen,back_again]
    check(looks,"both sharks of the dig turn to the van and back: "+names)
    check(temple.get_node("Cleaner").find_children("Brush*","MeshInstance3D",true,false).size() == 2,"the brush turns with the shark that holds it")
    # Carved sharks: whole statues and heads on the walls, not balls and cones.
    var statues: int = (temple.get_node("Temple_shark") as MultiMeshInstance3D).multimesh.instance_count
    var busts: int = (temple.get_node("Temple_bust") as MultiMeshInstance3D).multimesh.instance_count
    check(statues >= 10 and busts >= 20 and temple.get_node("GoldShark") is MeshInstance3D,"%d carved sharks stand outside and %d heads look out of the walls" % [statues,busts])
    # Thin parts near a surface are drawn only from near by, so they cannot flicker from the air.
    var near_only := true
    for title: String in ["Fine_box","Trim_box","Paving_box"]:
        var thin := temple.get_node_or_null(title) as MultiMeshInstance3D
        near_only = near_only and thin != null and thin.visibility_range_end > 0.0 and thin.visibility_range_end <= 130.0
    check(near_only and (temple.get_node("Steps_box") as MultiMeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"thin detail has a short draw distance and the treads cast no shadow stripes")
    # The megalodon: in through the jaws, out under the spine.
    await put(Site.DIG.x,Site.DIG.y+Site.SKELETON_SOUTH-9.0,1.0)
    var bones: Dictionary = await drive(Site.DIG.x,Site.DIG.y+Site.SKELETON_NORTH+8.0,1.0)
    check(bones.passed and bones.lean > 0.97 and bones.drift < 1.2 and bones.wheels == 4,"the van drives through the jaws and under the spine")
    check(game.found_places.has("megalodon"),"the dig is found on the way")
    var spot: Dictionary = Site.DIG_POI
    check(absf(level_under(Vector2(spot.x,spot.z))-course.sample(spot.x,spot.z)) < 0.3,"the map mark of the dig is on open ground")
    spot = Site.TEMPLE_POI
    check(absf(level_under(Vector2(spot.x,spot.z))-course.sample(spot.x,spot.z)) < 0.3,"the map mark of the temple is on open ground")
    # The test runs faster than the clock, so the door sound is still playing here, and the
    # engine would report it as a leak at exit. The sound thread needs real time to let it go.
    (temple.get_node("StoneGrind") as AudioStreamPlayer3D).stop()
    await process_frame
    OS.delay_msec(150)
    await process_frame
    quit(int(failures != 0))
