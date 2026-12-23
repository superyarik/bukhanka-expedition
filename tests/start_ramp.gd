extends SceneTree
## Concrete inspection ramp beside the road at the start. The free ride begins on its deck;
## the van drives off and over it in both directions with the real pedals. Run with --fixed-fps 120.
const Site = preload("res://start_ramp_layout.gd")
const Routes = preload("res://bus_routes.gd")
var game: Node3D
var car: Vehicle
var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func on_deck() -> bool:
    for wheel: Wheel in car.wheel_array:
        if not wheel.is_colliding() or not is_instance_valid(wheel.last_collider) or not wheel.last_collider.is_in_group("Road"):
            return false
    return true

func release() -> void:
    for action in ["Throttle","Brakes","Steer Left","Steer Right"]:
        Input.action_release(action)

## Holds the ramp axis like a driver does: aims at a point on it 4 m ahead, keeps about 3 m/s.
## The ground before the front incline falls 20 % towards the road, so the correction is firm.
func hold_axis(forward: float) -> void:
    var way := Vector2(Site.CENTER.x-car.global_position.x,forward*4.0)
    var nose := -car.global_basis.z
    var adjust := wrapf(atan2(way.x,way.y)-atan2(nose.x,nose.z),-PI,PI)
    release()
    if absf(adjust) > 0.01:
        Input.action_press("Steer Left" if adjust>0.0 else "Steer Right",clampf(absf(adjust)*4.0,0.0,1.0))
    if car.linear_velocity.length() < 3.0:
        Input.action_press("Throttle",0.55)

## Drives along the ramp axis until the van passes `to_z`. Returns what happened on the way;
## the height, the lean and the side drift count only over the ramp itself.
func drive_to(to_z: float, forward: float) -> Dictionary:
    var top := -INF
    var lean := 1.0
    var drift := 0.0
    var on_top := false
    var passed := false
    for i in 3000:
        hold_axis(forward)
        await physics_frame
        if absf(car.global_position.z-Site.CENTER.y) < Site.HALF_LENGTH:
            top = maxf(top,car.global_position.y)
            lean = minf(lean,car.global_basis.y.dot(Vector3.UP))
            drift = maxf(drift,absf(car.global_position.x-Site.CENTER.x))
        on_top = on_top or (absf(car.global_position.z-Site.CENTER.y)<1.0 and on_deck())
        if (car.global_position.z-to_z)*forward > 0.0:
            passed = true
            break
    release()
    Input.action_press("Brakes")
    await ticks(240)
    release()
    return {"passed":passed,"top":top,"lean":lean,"drift":drift,"on_top":on_top,"wheels":car.get_wheel_contact_count()}

func cross(from_z: float, to_z: float) -> Dictionary:
    var forward := signf(to_z-from_z)
    var x := Site.CENTER.x
    game._teleport(Vector3(x,game.course.sample(x,from_z)+0.63,from_z),PI if forward>0.0 else 0.0)
    await ticks(90)
    return await drive_to(to_z,forward)

func _probe() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    var ramp: Node3D = game.course.get_node_or_null("StartRamp")
    if ramp == null:
        check(false,"the ramp is built with the course")
        quit(1)
        return
    await ticks(360)
    var c := Site.CENTER
    var ground: float = game.course.sample(c.x,c.y)
    print("START pos=",car.global_position," deck=",ramp.deck_y," ground=",ground)
    check(absf(ramp.deck_y-ground-Site.RISE) < 0.01 and Site.RISE >= 0.9 and Site.RISE <= 1.3,"the deck stands about a metre above the ground")
    check(game.free_mode and absf(car.global_position.x-c.x)<0.1 and absf(car.global_position.z-c.y)<0.3,"the free ride starts in the middle of the deck")
    check(on_deck() and car.get_wheel_contact_count()==4,"all four wheels stand on the ramp")
    check(car.global_position.y > ramp.deck_y+0.2 and car.global_position.y < ramp.deck_y+0.9,"the van rests on the deck, not in it and not above it")
    check(car.global_basis.y.dot(Vector3.UP) > 0.995 and car.linear_velocity.length() < 0.05,"the van stands level and still without the brake")
    check((-car.global_basis.z).dot(Vector3.BACK) > 0.99,"the van faces along the road, the same way as on the road start")
    check(game.course.grass_coverage(c.x,c.y) == 0.0 and game.course.grass_coverage(c.x-Site.HALF_WIDTH-2.0,c.y) > 0.6,"no grass tracks are stamped on the concrete, the grass beside it keeps them")
    check(c.x-Site.HALF_WIDTH > game.course.HALF_WIDTH+1.5,"the ramp leaves the road and its shoulder free")
    var stop: Vector2 = Routes.STOPS["kordon"]["park"]
    check(not Site.footprint(stop) and absf(stop.x-c.x) > Site.HALF_WIDTH+3.0,"the bus stop at the cordon stays clear")

    # Off the deck by the front incline, the way a new player leaves it.
    var front: float = c.y+Site.HALF_LENGTH
    var back: float = c.y-Site.HALF_LENGTH
    var leaving: Dictionary = await drive_to(front+4.0,1.0)
    print("LEFT pos=",car.global_position," ",leaving)
    check(leaving.passed and leaving.lean > 0.95 and leaving.drift < 0.3 and leaving.wheels==4,"the van rolls down the front incline onto the ground without tipping")
    check(car.global_position.y < game.course.sample(car.global_position.x,car.global_position.z)+0.9,"after the incline the van is back on the ground")

    # Over the whole ramp, both ways.
    for way: Array in [["from the front",front+16.0,back-5.0],["from the back",back-12.0,front+5.0]]:
        var run: Dictionary = await cross(way[1],way[2])
        print("CROSS ",way[0]," ",run)
        check(run.passed and run.on_top,"the van climbs the ramp %s, crosses the deck and comes down" % way[0])
        check(run.top > ramp.deck_y+0.2 and run.top < ramp.deck_y+1.1,"it goes over the deck %s, without a jump" % way[0])
        check(run.lean > 0.95 and run.drift < 0.3 and run.wheels==4,"it stays upright and on the beams %s" % way[0])

    # The road start of the timed run and of the evacuation is where it was.
    game.reset_vehicle()
    await ticks(120)
    check(car.global_position.distance_to(game.course.point_at(0.0)) < 1.0,"reset_vehicle still puts the van on the road start")
    game._new_run()
    await ticks(120)
    check(not game.free_mode and car.global_position.distance_to(game.course.point_at(0.0)) < 1.0,"a timed run starts on the road")
    game._open_world()
    await ticks(240)
    check(game.free_mode and on_deck() and absf(car.global_position.z-c.y)<0.3,"back to the free ride: the van is on the deck again")
    check(game.last_safe.distance_to(car.global_position) < 1.0,"the evacuation point of a fresh free ride is the deck")
    # The slot between the beams must not look like a pit to the landing check.
    Input.action_press("toggle_flight")
    await ticks(2)
    Input.action_release("toggle_flight")
    await ticks(300)
    var flew: bool = game.flight.active and game.flight.altitude() > 1.5
    Input.action_press("toggle_flight")
    await ticks(2)
    Input.action_release("toggle_flight")
    for frame in 900:
        await physics_frame
        if not game.flight.active:
            break
    await ticks(120)
    check(flew and not game.flight.active and on_deck() and car.get_wheel_contact_count()==4,"a take-off from the deck can land back on the deck")
    quit(int(failures != 0))
