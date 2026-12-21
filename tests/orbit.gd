extends SceneTree
var failures := 0
var lab: Node3D
func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)
func _initialize() -> void:
    call_deferred("_probe")
func frames(n: int) -> void:
    for i in n:
        await physics_frame
func mouse(down: bool, b: int = MOUSE_BUTTON_LEFT) -> void:
    var e := InputEventMouseButton.new()
    e.button_index = b
    e.pressed = down
    e.position = Vector2(510,290)
    root.push_input(e,true)
func mouse_drag(d: Vector2) -> void:
    var e := InputEventMouseMotion.new()
    e.relative = d
    e.position = Vector2(510,290)+d
    e.button_mask = MOUSE_BUTTON_MASK_LEFT
    root.push_input(e,true)
func touch(i: int, p: Vector2, down: bool) -> void:
    var e := InputEventScreenTouch.new()
    e.index = i
    e.position = p
    e.pressed = down
    root.push_input(e,true)
func drag(i: int, p: Vector2, d: Vector2) -> void:
    var e := InputEventScreenDrag.new()
    e.index = i
    e.position = p+d
    e.relative = d
    root.push_input(e,true)
func _probe() -> void:
    lab = load("res://lab.tscn").instantiate()
    root.add_child(lab)
    current_scene = lab
    await frames(180)
    if not lab.has_method("_orbit_motion"):
        check(false,"orbit input wired to the playable scene")
        quit(1)
        return
    var ride: Vehicle = lab.car
    var camera: Camera3D = lab.chase
    var start := ride.position
    if not lab.touch_ui:
        Input.action_press("Throttle")
        mouse(true)
        mouse_drag(Vector2(155,-35))
        mouse(false)
        await frames(37)
        check(lab.camera_mode == 3 and absf(lab.orbit_yaw) > 0.9,"mouse drag goes to side view")
        check(ride.throttle_input > 0.97,"mouse camera leaves throttle held")
        var saved: float = lab.orbit_yaw
        mouse_drag(Vector2(140,90))
        check(is_equal_approx(lab.orbit_yaw,saved),"mouse released stops orbit")
        mouse(true,MOUSE_BUTTON_WHEEL_UP)
        await frames(16)
        check(lab.orbit_distance < 7.9,"wheel zooms in")
        mouse(true)
        mouse_drag(Vector2(338,-3000))
        mouse(false)
        await frames(50)
        check(lab.orbit_pitch <= deg_to_rad(72.0),"pitch clamps above the ground")
        check(absf(lab.orbit_yaw) > 2.5,"horizontal orbit reaches opposite side")
        await frames(240)
        check(ride.position.distance_to(start) > 2.0,"car actually moves during camera orbit")
        var target := ride.global_position + Vector3.UP*0.79
        check(-camera.global_basis.z.dot((target-camera.global_position).normalized()) > 0.995,"camera looks at car")
        var e := InputEventKey.new()
        e.physical_keycode=KEY_V
        e.keycode=KEY_V
        e.pressed=true
        root.push_input(e,true)
        await frames(12)
        check(lab.camera_mode == 0,"V restores chase view")
        Input.action_release("Throttle")
    else:
        touch(0,Vector2(890,450),true)
        touch(1,Vector2(65,450),true)
        drag(0,Vector2(890,450),Vector2(-20,-20))
        await frames(29)
        check(lab.camera_mode == 0,"movement on a pedal does not orbit")
        touch(2,Vector2(460,290),true)
        drag(2,Vector2(460,290),Vector2(156,0))
        await frames(30)
        check(lab.camera_mode == 3 and absf(lab.orbit_yaw) > 0.9,"third touch orbits from open world")
        check(ride.throttle_input > .9 and ride.steering_input > .55,"gas and steering stay held while orbiting")
        var saved: float = lab.orbit_yaw
        touch(2,Vector2(616,290),false)
        drag(2,Vector2(615,290),Vector2(80,0))
        await frames(9)
        check(is_equal_approx(lab.orbit_yaw,saved) and ride.throttle_input > .9,"ending camera gesture leaves pedals held")
        touch(0,Vector2(890,450),false)
        touch(1,Vector2(65,450),false)
        await frames(20)
        check(ride.throttle_input == 0.0,"touch controls release normally")
    print("ORBIT failures=",failures)
    quit(0 if failures==0 else 1)
