extends SceneTree
var game: Node3D
var car: Vehicle
var fails := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, label: String) -> void:
    print(("PASS " if yes else "FAIL ")+label)
    fails += int(not yes)

func ticks(n: int) -> void:
    for frame in n:
        await physics_frame

func cycle() -> void:
    var e := InputEventKey.new()
    e.physical_keycode = KEY_M
    e.pressed = true
    Input.parse_input_event(e)
    await ticks(5)
    e = InputEventKey.new()
    e.physical_keycode = KEY_M
    Input.parse_input_event(e)
    await ticks(5)

func slab(x: float, surface: String) -> void:
    var rail := StaticBody3D.new()
    rail.add_to_group(surface)
    var collision := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(3.0,0.3,58.0)
    collision.shape = box
    rail.add_child(collision)
    game.add_child(rail)
    rail.position = Vector3(x,27.0,49.0)

func run(selected: int) -> Vector2:
    game.set_mode(selected,false)
    game._teleport(Vector3(0,27.79,31.0),PI)
    await ticks(85)
    check(car.wheel_array.all(func(w: Wheel) -> bool: return w.is_colliding()) and car.front_left_wheel.surface_type!=car.front_right_wheel.surface_type,"both axles meet split tire grip on real colliders")
    var delta := 0.0
    var best := 0.0
    Input.action_press("Throttle",0.75)
    for i in 530:
        await physics_frame
        var forward := -car.global_basis.z
        var desired := atan2(-car.position.x*0.32,1.0)
        var aim := atan2(forward.x,forward.z)
        var adjust := wrapf(desired-aim,-PI,PI)
        Input.action_release("Steer Left")
        Input.action_release("Steer Right")
        if absf(adjust)>0.02:
            Input.action_press("Steer Left" if adjust>0.0 else "Steer Right",clampf(absf(adjust)*1.5,0.0,0.55))
        delta = maxf(delta,maxf(absf(car.front_left_wheel.spin-car.front_right_wheel.spin),absf(car.rear_left_wheel.spin-car.rear_right_wheel.spin)))
        best = maxf(best,car.position.z-31.0)
        if absf(car.position.x)>2.0 or car.position.z>72.0: break
    for action: String in ["Throttle","Steer Left","Steer Right"]:
        Input.action_release(action)
    return Vector2(delta,best)

func _probe() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    await ticks(62)
    check(game.mode==1,"starts in 4H")
    for selected in [2,3]:
        await cycle()
        check(game.mode==selected,"M cycles to transfer mode %d" % selected)
    if game.mode!=3:
        quit(1)
        return
    check(car.front_axle.get("differential_locked") == true and car.rear_axle.get("differential_locked") == true,"both driven axle differentials lock")
    var locked_final: float = car.final_drive
    car.linear_velocity = Vector3(0,0,3.8)
    await cycle()
    check(game.mode==3,"mode switches are rejected while rolling")
    game._teleport(game.course.point_at(11.0)+Vector3.UP*0.62,PI)
    await ticks(85)
    await cycle()
    check(game.mode==0 and car.front_axle.get("differential_locked") == false and car.rear_axle.get("differential_locked") == false,"cycling back to 2H unlocks both axles")
    slab(1.50,"TestIce")
    slab(-1.50,"Road")
    car.coefficient_of_friction["TestIce"] = 0.043
    car.longitudinal_grip_ratio["TestIce"] = 0.75
    car.lateral_grip_assist["TestIce"] = 0.0
    car.rolling_resistance["TestIce"] = 0.55
    car.tire_stiffnesses["TestIce"] = 0.40
    var open := await run(2)
    check(is_equal_approx(locked_final,car.final_drive),"locked mode keeps the same low gearing as 4L")
    var locked := await run(3)
    print("SPLIT GRIP open / locked max wheel-speed gap and distance ",open," / ",locked)
    check(open.x>1.0 and locked.x<0.001,"lock keeps left and right shaft speeds coupled on both axles")
    check(locked.y>3.0 and locked.y>open.y+2.0,"locked low pulls forward where open low stalls")
    Input.action_release("Throttle")
    await ticks(20)
    check(absf(car.front_left_wheel.spin-car.front_right_wheel.spin)<0.001,"axle stays locked off throttle")
    quit(int(fails!=0))
