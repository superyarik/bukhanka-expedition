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

func touch_drop(down: bool) -> void:
    var e := InputEventScreenTouch.new()
    e.index=5
    e.position=Vector2(686,341)
    e.pressed=down
    root.push_input(e,true)

func _probe() -> void:
    game=load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene=game
    check(InputMap.has_action("flight_cut_engines"),"cut-engine control registered in the released scene")
    if failures!=0:
        quit(1)
        return
    var ride: Vehicle=game.car
    var flight=game.flight
    var p := Vector3(289.0,game.course.sample(289.0,157.0)+0.60,157.0)
    game._teleport(p,PI)
    await ticks(65)
    await press("flight_cut_engines")
    check(not flight.active and not ride.freeze,"cut control does nothing on wheels")
    await press("toggle_flight")
    await ticks(240)
    Input.action_press("flight_up")
    await ticks(475)
    Input.action_release("flight_up")
    await ticks(85)
    var from:=ride.position
    if game.touch_ui:
        game._set_touch_menu(true)
        await ticks(3)
        touch_drop(true)
        await ticks(3)
        touch_drop(false)
        game._set_touch_menu(false)
    else:
        await press("flight_cut_engines")
    await ticks(31)
    check(flight.active and flight.engine_cut and not flight.drop_flare and ride.position.y<from.y-0.18,"engines go out and van enters ballistic drop")
    check(flight.engine_power<0.03 and flight.thrust_discs.all(func(fx: Node3D)->bool: return not fx.visible),"thrust jets off")
    flight.sync_engine_spill(1.0)
    check(flight.engine_spills.all(func(light: SpotLight3D)->bool: return not light.visible),"no blue ground lights while engines are off")
    var min_v := 0.0
    var ignition_altitude := -1.0
    var minimum_altitude := INF
    var terminal := -INF
    var last := ride.position.y
    for i in 900:
        await physics_frame
        if flight.active:
            last=ride.position.y
            terminal=float(flight.velocity.y)
            minimum_altitude=minf(minimum_altitude,float(flight.altitude()))
            min_v=minf(min_v,terminal)
            if flight.drop_flare and ignition_altitude<0.0:
                ignition_altitude=float(flight.altitude())
        else:
            break
    print("DROP start=",from.y," ignite=",ignition_altitude," fastest=",min_v," last_speed=",terminal," last delta=",last-ride.position.y)
    check(min_v<-11.0 and ignition_altitude>2.0 and ignition_altitude<19.0,"meaningful free fall before late adaptive ignition")
    check(not flight.active and not ride.freeze and ride.is_physics_processing() and absf(terminal)<0.80 and absf(last-ride.position.y)<0.09,"gentle touchdown without teleport and normal solver restored")
    await ticks(85)
    check(ride.get_wheel_contact_count()==4 and not flight.fx.visible,"wheels deployed and on the ground")
    var after:=ride.position
    Input.action_press("Throttle")
    await ticks(210)
    Input.action_release("Throttle")
    check(ride.position.distance_to(after)>1.0,"ground driving resumes")
    quit(int(failures!=0))
