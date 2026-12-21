extends SceneTree

var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func drive_to(ride: Vehicle, heading: Vector3, direction: float, policy_switch: bool) -> bool:
    var prior_speed := ride.linear_velocity.length()
    var committed := false
    for i in 720:
        await physics_frame
        var signed_speed := ride.linear_velocity.dot(heading) * direction
        var new_gear := ride.current_gear * direction > 0
        if new_gear and not committed:
            print("PEDAL switch direction=", direction, " speed=", ride.linear_velocity.length(), " prior=", prior_speed, " ticks=", i)
            if policy_switch and prior_speed > 0.95:
                return false
            committed = true
        elif not new_gear and policy_switch and i > 2 and (ride.brake_input < 0.9 or ride.throttle_input > 0.05):
            return false
        if committed and new_gear and signed_speed > 1.8:
            print("PEDAL driving direction=", direction, " speed=", signed_speed, " ticks=", i)
            return true
        prior_speed = ride.linear_velocity.length()
    print("PEDAL timeout direction=", direction, " velocity=", ride.linear_velocity, " gear=", ride.current_gear)
    return false

func brake_to_stop(ride: Vehicle) -> bool:
    for i in 720:
        await physics_frame
        if i > 3 and (ride.current_gear != -1 or ride.brake_input < 0.9 or ride.throttle_input > 0.05):
            return false
        if ride.linear_velocity.length() < 0.35:
            print("PEDAL stopped speed=", ride.linear_velocity.length(), " ticks=", i)
            return true
    print("PEDAL stop timeout velocity=", ride.linear_velocity)
    return false

func _probe() -> void:
    var lab = load("res://lab.tscn").instantiate()
    root.add_child(lab)
    current_scene = lab
    var ride: Vehicle = lab.car
    check(InputMap.has_action("drive_backward"), "separate automatic backward pedal available")
    if failures > 0:
        quit(1)
        return
    var service_bound := false
    for event in InputMap.action_get_events("Brakes"):
        if event is InputEventKey and event.physical_keycode == KEY_SPACE:
            service_bound = true
    check(service_bound, "Space is the dedicated ground service brake")
    var x := -367.0
    var z := -91.0
    lab._teleport(Vector3(x,lab.course.sample(x,z)+0.64,z),PI/2.0)
    await ticks(150)
    var heading: Vector3 = -ride.global_basis.z
    Input.action_press("drive_backward")
    check(await drive_to(ride,heading,-1.0,false), "automatic S backs up from rest and develops speed")
    Input.action_release("drive_backward")
    Input.action_press("Throttle")
    await ticks(2)
    check(ride.current_gear == -1 and ride.brake_input > 0.9 and ride.throttle_input < 0.05, "W brakes first when rolling backward")
    check(await drive_to(ride,heading,1.0,true), "holding W engages forward after nearly stopped and drives")
    Input.action_release("Throttle")
    Input.action_press("drive_backward")
    await ticks(2)
    check(ride.current_gear >= 1 and ride.brake_input > 0.9 and ride.throttle_input < 0.05, "S brakes first when rolling forward")
    check(await drive_to(ride,heading,-1.0,true), "holding S engages reverse after nearly stopped and drives")
    Input.action_press("Brakes")
    check(await brake_to_stop(ride), "Space overrides accelerator and stops without selecting another gear")
    Input.action_release("drive_backward")
    Input.action_release("Brakes")
    lab.reset_vehicle()
    await ticks(100)
    Input.action_press("toggle_transmission")
    await ticks(2)
    Input.action_release("toggle_transmission")
    Input.action_press("drive_backward")
    await ticks(3)
    check(lab.manual_transmission and ride.current_gear == 1 and ride.throttle_input < 0.05, "S doesn't select reverse in manual")
    Input.action_release("drive_backward")
    print("PEDALS failures=", failures)
    quit(int(failures != 0))
