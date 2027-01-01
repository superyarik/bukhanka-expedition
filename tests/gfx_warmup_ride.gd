extends "res://tests/gfx_warmup.gd"
## What a ride adds to the world, the warm-up of a phone knows too: after each of these scenes the whole world is
## compared with it again. Run with -- --mobile-quality and --fixed-fps 120.
const Site = preload("res://lost_temple_layout.gd")
const BusRoutes = preload("res://bus_routes.gd")
const BOAT := 2 # a trailer
var game: Node3D
var car: Vehicle

func _run() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    await ticks(20)
    car = game.car
    check(ShaderWarmup.wanted(),"the warm-up knows the world: run with -- --mobile-quality")
    for scene: Callable in [_mud,_van_in_the_air,_trailer_in_the_ford,_winter,_night,_temple,_bus_lap,_eight_by_eight]:
        var title := scene.get_method().trim_prefix("_").replace("_"," ")
        var yes: bool = await scene.call()
        var missing := _missing(game.warmup,game)
        var unseen := _unseen(game)
        check(yes and missing.is_empty() and unseen.is_empty(),"%s%s: each material is warmed, missing %s, unseen %s" % [title,"" if yes else " DID NOT HAPPEN",missing,unseen])
    (game.course.get_node("LostTemple/StoneGrind") as AudioStreamPlayer3D).stop() # as in lost_temple.gd: the door still sounds
    await process_frame
    OS.delay_msec(150)
    await process_frame
    print("GFX_WARMUP_RIDE failures=",failures)
    quit(int(failures>0))

func _hold(action: String, n: int) -> void:
    Input.action_press(action)
    await ticks(n)
    Input.action_release(action)

func _put(x: float, z: float, yaw: float) -> void:
    game._teleport(Vector3(x,game.course.sample(x,z)+0.65,z),yaw)
    await ticks(120)

## Wheels that spin in wet ruts, and a van as dirty as it gets.
func _mud() -> bool:
    var z := 100.0
    game._teleport(game.course.point_at(z)+Vector3.UP*0.64,game.course.yaw_at(z))
    car.axis_lock_linear_x = true
    car.axis_lock_linear_z = true
    await ticks(120)
    await _hold("Throttle",280)
    car.axis_lock_linear_x = false
    car.axis_lock_linear_z = false
    game.grime.set_grime(1.0)
    await ticks(10)
    return game.mud_fx.total_spawned>0 and game.grime.level>0.9

func _van_in_the_air() -> bool:
    return await _fly()

## Up with the smoke, a cut of the engines, and down again.
func _fly() -> bool:
    game.flight.start()
    await ticks(240)
    var up: bool = game.flight.active
    await _hold("flight_cut_engines",4)
    await ticks(60)
    game.flight.stop()
    await ticks(120)
    return up

func _trailer_in_the_ford() -> bool:
    await _put(468,62,PI)
    var rig: Node3D = game.trailer_rig
    var boat: RigidBody3D = rig.trailers[BOAT]
    var yaw: float = car.global_rotation.y-PI
    boat.global_transform = Transform3D(Basis(Vector3.UP,yaw),car.global_position-Vector3(sin(yaw),0.0,cos(yaw))*(rig.LENGTHS[BOAT]+rig.hitch_offset().z))
    PhysicsServer3D.body_set_state(boat.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,boat.global_transform)
    rig._connect_hitch(boat)
    var wet := is_finite(game.course.water_y_at_contact(car.wheel_array[0].last_collision_point))
    await _hold("Throttle",240)
    await _hold("Brakes",120)
    var hitched: bool = rig.attached==boat
    rig.detach()
    return wet and hitched

## Snow in the air and on the ground, and the ruts of the van in it.
func _winter() -> bool:
    game.winter.toggle()
    await _put(0,20,PI)
    await ticks(2400) # the snow takes 20 s to lie
    await _hold("Throttle",240)
    await _hold("Brakes",120)
    return game.winter.cover>0.9

## With every lamp of the van.
func _night() -> bool:
    game.day_night.toggle()
    await ticks(300)
    game.lamps.set_fog(true)
    await _hold("Brakes",30)
    await _hold("drive_backward",60)
    await _hold("Steer Left",90)
    return game.day_night.blend>0.9 and game.lamps.beams[0].visible

## From the north plate through the door into the tomb.
func _temple() -> bool:
    var temple: Node3D = game.course.get_node("LostTemple")
    var at := Site.origin()
    await _put(at.x,at.z+Site.HALF+2.0,0.0)
    for i in 3000:
        if car.linear_velocity.length()<4.0: Input.action_press("Throttle",0.5)
        else: Input.action_release("Throttle")
        await physics_frame
        if car.global_position.z<at.z+1.0: break
    Input.action_release("Throttle")
    await _hold("Brakes",120)
    return temple.openings>0 and car.global_position.z<at.z+1.0

## Passengers aboard and sharks at the stop.
func _bus_lap() -> bool:
    await _put(0,20,PI)
    car.freeze = true
    game.bus.seed = 10
    var stop: Dictionary = BusRoutes.STOPS.proseka
    car.global_transform = Transform3D(Basis(Vector3.UP,stop.yaw),Vector3(stop.park.x,game.course.sample(stop.park.x,stop.park.y)+0.41,stop.park.y))
    PhysicsServer3D.body_set_state(car.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,car.global_transform)
    for i in 1200:
        await physics_frame
        if i>10 and not game.bus.locked(): break
    await ticks(150)
    car.freeze = false
    return game.bus.active() and game.bus.sharks.seated().size()>0

## Both bodies, on the ground and in the air, dirty.
func _eight_by_eight() -> bool:
    var flown := 0
    for variant in 2:
        game._set_eight_variant(variant)
        await _put(289,157,PI)
        game.grime.set_grime(1.0)
        flown += int(await _fly() and car.eight_by_eight_variant==variant)
    return flown==2
