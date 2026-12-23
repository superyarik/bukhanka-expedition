extends SceneTree
var game
var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, what: String) -> void:
    print(("PASS " if yes else "FAIL ") + what)
    failures += int(not yes)

func ticks(n: int) -> void:
    for frame in n:
        await physics_frame

func press(action: String) -> void:
    Input.action_press(action)
    await ticks(2)
    Input.action_release(action)
    await ticks(2)

func _probe() -> void:
    game=load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene=game
    var ride:Vehicle=game.car
    var flight=game.flight
    var p := Vector3(289.0,game.course.sample(289.0,157.0)+0.60,157.0)
    game._teleport(p,PI)
    await ticks(55)
    await press("toggle_flight")
    await ticks(220)
    Input.action_press("flight_up")
    await ticks(405)
    Input.action_release("flight_up")
    Input.action_press("Throttle")
    await ticks(112)
    var prior_speed:float=flight.velocity.z
    Input.action_release("Throttle")
    await press("flight_cut_engines")
    await ticks(18)
    var preserved:float=flight.velocity.z
    check(prior_speed>7.0 and absf(preserved-prior_speed)<1.1 and flight.engine_cut,"cut respects forward inertia until late flare")
    var min_y:=ride.position.y
    for i in 900:
        await physics_frame
        min_y=minf(min_y,ride.position.y)
        if not flight.active:
            break
    var run:=Vector2(ride.linear_velocity.x,ride.linear_velocity.z).length() if not flight.active else -1.0
    var along:=ride.linear_velocity.dot(-ride.global_basis.z)
    await ticks(45)
    print("MOVING touchdown active=",flight.active," flare=",flight.drop_flare," pos=",ride.position," contacts=",ride.get_wheel_contact_count()," v=",ride.linear_velocity," fv=",flight.velocity)
    check(not flight.active and ride.get_wheel_contact_count()==4 and run>2.0 and run<7.5 and along>2.0 and ride.linear_velocity.length()<7.5,"moving drop brakes to a small run and rolls on four wheels (%.1f m/s at touchdown)" % run)
    check(min_y>=p.y-0.09 and ride.position.z>p.z+15.0,"coasts over the map without penetrating the ground")
    var landing:=Vector3(282.0,game.course.sample(282.0,182.0)+0.60,182.0)
    game._teleport(landing,PI)
    await ticks(70)
    await press("toggle_flight")
    await ticks(245)
    Input.action_press("flight_up")
    await ticks(330)
    Input.action_release("flight_up")
    await ticks(100)
    var top:=StaticBody3D.new()
    top.collision_layer=1
    var col:=CollisionShape3D.new()
    var roof:=BoxShape3D.new()
    roof.size=Vector3(7,3.8,7)
    col.shape=roof
    top.add_child(col)
    game.add_child(top)
    top.global_position=landing+Vector3.UP*1.35
    await ticks(3)
    await press("flight_cut_engines")
    var entered_flare := false
    var refused := false
    for i in 900:
        await physics_frame
        entered_flare=entered_flare or flight.drop_flare
        if entered_flare and not flight.drop_flare and not flight.engine_cut:
            refused=flight.active
            break
    await ticks(150)
    check(entered_flare and refused and flight.active and flight.altitude()>2.3 and ride.position.y>landing.y+4.0,"roof is rejected and engines take van back to safe hover")
    quit(int(failures!=0))
