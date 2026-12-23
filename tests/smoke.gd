extends SceneTree
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    if ok:
        print("PASS ", label)
    else:
        failures += 1
        printerr("FAIL ", label)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func _run() -> void:
    var scene = load("res://lab.tscn")
    if scene == null:
        check(false, "main scene exists and loads")
        quit(1)
        return
    var lab = scene.instantiate()
    root.add_child(lab)
    current_scene = lab
    await ticks(180)
    var car = lab.car
    check(lab.free_mode and not lab.run.is_finished(), "free roam by default")
    check(car.get_wheel_contact_count() == 4, "four wheels at spawn")
    check(lab.mode == 1 and car.drive_wheels.size() == 4, "4H is the default")
    check(lab.set_mode(0) and car.drive_wheels.size() == 2, "2H drives two wheels")
    check(lab.set_mode(1) and car.drive_wheels.size() == 4, "4H drives four wheels")
    var standard = car.get_gear_ratio(1)
    check(lab.set_mode(2) and car.get_gear_ratio(1) > standard * 1.8, "4L raises ratio")
    check(lab.set_mode(0), "switch back at rest")
    var begin: Vector3 = car.global_position
    Input.action_press("Throttle")
    await ticks(360)
    print("DISPLACEMENT ", car.global_position - begin)
    check(car.global_position.z > begin.z + 2.0 and car.global_position.is_finite(), "throttle moves forward toward course")
    check(not lab.set_mode(2), "do not shift transfer at speed")
    Input.action_press("Steer Left")
    await ticks(30)
    check(car.throttle_input > 0.9 and absf(car.steering_input) > 0.40, "steering and accelerator are simultaneous")
    Input.action_release("Throttle")
    Input.action_release("Steer Left")
    lab.reset_vehicle()
    await ticks(100)
    # The free ride begins on the ramp beside the road; a reset goes to the stage start on the road.
    var stage_start: Vector3 = lab.course.point_at(0.0)
    check(Vector2(car.global_position.x-stage_start.x,car.global_position.z-stage_start.z).length() < 0.6 and absf(car.global_position.y-stage_start.y) < 1.0, "reset returns to stage spawn")
    var touch_buttons := 0
    for node in root.find_children("*", "TouchScreenButton", true, false):
        touch_buttons += 1
    check(touch_buttons >= 7, "mobile control bindings exist")
    print("SMOKE failures=", failures)
    quit(1 if failures else 0)
