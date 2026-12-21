extends SceneTree
func _initialize() -> void:
    call_deferred("_probe")
func touch(index: int, where: Vector2, down: bool) -> void:
    var ev := InputEventScreenTouch.new()
    ev.index = index
    ev.position = where
    ev.pressed = down
    root.push_input(ev,true)
func _probe() -> void:
    var lab = load("res://lab.tscn").instantiate()
    root.add_child(lab)
    current_scene = lab
    await process_frame
    touch(0,Vector2(890,450),true)
    touch(1,Vector2(65,450),true)
    for i in 28:
        await physics_frame
    var combo: bool = lab.car.throttle_input > 0.9 and lab.car.steering_input > 0.55
    touch(1,Vector2(65,450),false)
    for i in 28:
        await physics_frame
    var independent: bool = lab.car.throttle_input > 0.9 and absf(lab.car.steering_input) < 0.03
    touch(0,Vector2(890,450),false)
    for i in 28:
        await physics_frame
    var release: bool = is_zero_approx(lab.car.throttle_input)
    print("TOUCH simultaneous=",combo," independent_release=",independent," final_release=",release)
    quit(0 if combo and independent and release else 1)
