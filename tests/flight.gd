extends SceneTree
var lab: Node3D
var failures := 0
func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)
func ticks(n: int) -> void:
    for i in n:
        await physics_frame
func push(action: String) -> void:
    Input.action_press(action)
    await ticks(2)
    Input.action_release(action)
    await ticks(3)
func touch(i: int,p: Vector2,down: bool) -> void:
    var e := InputEventScreenTouch.new()
    e.index = i; e.position=p; e.pressed=down
    root.push_input(e,true)
func _initialize() -> void:
    call_deferred("_probe")
func _probe() -> void:
    lab = load("res://lab.tscn").instantiate()
    root.add_child(lab)
    current_scene = lab
    if not InputMap.has_action("toggle_flight") or not is_instance_valid(lab.get("flight")):
        check(false,"flight controls exist in released scene")
        quit(1)
        return
    await ticks(100)
    var ride: Vehicle = lab.car
    var launch := ride.global_position
    check(not lab.flight.active and ride.is_physics_processing(),"starts on wheels")
    if lab.touch_ui:
        lab._set_touch_menu(true)
        await ticks(3)
        touch(2,Vector2(703,457),true); await ticks(3)
        touch(2,Vector2(703,457),false); await ticks(165)
        lab._set_touch_menu(false)
        check(lab.flight.active and ride.position.y>launch.y+2.2,"mobile flight button produces takeoff")
        var from := ride.global_position
        touch(0,Vector2(890,450),true)
        touch(2,Vector2(758,340),true)
        await ticks(185)
        touch(2,Vector2(758,340),false)
        touch(0,Vector2(890,450),false)
        check(ride.position.y>from.y+3.0 and ride.position.distance_to(from)>9.0,"mobile climbs and accelerates at once")
        print("FLIGHT failures=",failures)
        quit(int(failures!=0))
        return
    await push("toggle_flight")
    await ticks(230)
    check(lab.flight.active and ride.freeze and not ride.is_physics_processing(),"flight temporarily replaces ground solver")
    check(ride.position.y>launch.y+2.5,"actual takeoff above ground")
    check(lab.flight.fx.visible and lab.chase.far > 400.0,"hover hardware visible and aerial camera sees farther")
    var h0 := ride.position.y
    var z0 := ride.position.z
    Input.action_press("Throttle")
    Input.action_press("flight_up")
    await ticks(245)
    Input.action_release("flight_up")
    Input.action_release("Throttle")
    check(ride.position.z > z0+11.0 and ride.position.y > h0+6.0,"flies forward and climbs simultaneously")
    var heading := ride.global_basis.z
    Input.action_press("Steer Left")
    await ticks(125)
    Input.action_release("Steer Left")
    check(heading.dot(ride.global_basis.z)<0.7,"steering yaws body while airborne")
    var high := ride.position.y
    Input.action_press("flight_down")
    await ticks(85)
    Input.action_release("flight_down")
    check(ride.position.y < high-1.6 and lab.flight.active,"descend remains in flight")
    await push("toggle_flight")
    await ticks(760)
    check(not lab.flight.active and not ride.freeze and ride.is_physics_processing(),"automatic landing restores normal driving")
    check(ride.get_wheel_contact_count()>=3 and not lab.flight.fx.visible,"lands onto real ground and turns off hover hardware")
    var landing := ride.global_position
    Input.action_press("Throttle")
    await ticks(500)
    print("GROUND pos=",ride.global_position," start=",landing," gear=",ride.current_gear," rpm=",ride.motor_rpm," contact=",ride.get_wheel_contact_count()," v=",ride.linear_velocity," throttle=",ride.throttle_input," clutch=",ride.clutch_amount)
    Input.action_release("Throttle")
    check(ride.global_position.distance_to(landing)>1.0,"vehicle drives again after landing")
    await push("switch_mode")
    check(not lab.free_mode,"race remains available")
    await push("toggle_flight")
    check(not lab.flight.active and lab.run.done==0,"timed race cannot be bypassed by flight")
    print("FLIGHT failures=",failures)
    quit(int(failures!=0))
