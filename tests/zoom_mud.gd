extends SceneTree
var lab: Node3D
var failures := 0
func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)
func ticks(n: int) -> void:
    for i in n:
        await physics_frame
func wheel_button(b: int) -> void:
    var e := InputEventMouseButton.new()
    e.button_index = b
    e.pressed = true
    e.position = Vector2(510,290)
    root.push_input(e,true)
func finger(id: int,p: Vector2,down: bool) -> void:
    var e := InputEventScreenTouch.new()
    e.index=id;e.position=p;e.pressed=down
    root.push_input(e,true)
func swipe(id: int,p: Vector2,d: Vector2) -> void:
    var e := InputEventScreenDrag.new()
    e.index=id;e.position=p;e.relative=d
    root.push_input(e,true)
## The van stands on the road at z, and its rear left wheel alone spins for a moment.
func _spin_one(z: float) -> void:
    lab._teleport(lab.course.point_at(z)+Vector3.UP*0.64,lab.course.yaw_at(z))
    await ticks(110)
    lab.mud_fx.clear()
    lab.car.throttle_input=1.0
    lab.car.rear_left_wheel.spin=31.0
    lab.car.rear_right_wheel.spin=0.0
    for wheel: Wheel in [lab.car.rear_left_wheel,lab.car.rear_right_wheel]: wheel.local_velocity=Vector3.ZERO
    lab._update_mud(0.08)
func _initialize() -> void:
    call_deferred("_probe")
func _probe() -> void:
    lab = load("res://lab.tscn").instantiate()
    root.add_child(lab)
    current_scene = lab
    if not lab.has_method("_mud_strength") or not lab.has_method("_change_zoom"):
        check(false,"zoom and wheel mud integrated in main scene")
        quit(1)
        return
    await ticks(120)
    var ride: Vehicle = lab.car
    var camera: Camera3D = lab.chase
    var before := camera.global_position.distance_to(ride.global_position)
    if lab.touch_ui:
        finger(0,Vector2(890,450),true)
        finger(2,Vector2(385,280),true)
        finger(3,Vector2(505,280),true)
        swipe(3,Vector2(548,280),Vector2(43,0))
        await ticks(36)
        check(lab.camera_mode==0 and lab.zoom_factor<0.92,"pinch zooms in without changing view")
        check(ride.throttle_input>0.95,"pinch keeps throttle held")
        finger(2,Vector2(385,280),false)
        finger(3,Vector2(548,280),false)
        finger(0,Vector2(890,450),false)
        print("ZOOM_MUD failures=",failures)
        quit(int(failures!=0))
        return
    for i in 3:
        wheel_button(MOUSE_BUTTON_WHEEL_UP)
    await ticks(67)
    check(lab.camera_mode==0 and camera.global_position.distance_to(ride.global_position)<before-1.0,"scroll zoom on chase keeps the selected view")
    lab.camera_mode=2
    await ticks(48)
    var hood_before := camera.fov
    wheel_button(MOUSE_BUTTON_WHEEL_UP)
    await ticks(45)
    check(lab.camera_mode==2 and camera.fov<hood_before-1.0,"hood view changes field of view, not mode")
    for i in 40:
        wheel_button(MOUSE_BUTTON_WHEEL_UP)
    check(lab.zoom_factor>=0.58,"zoom has lower bound")
    for i in 40:
        wheel_button(MOUSE_BUTTON_WHEEL_DOWN)
    check(lab.zoom_factor<=1.75,"zoom has upper bound")
    check(lab._mud_strength("Road",6.4,0.0,1.0,true)==0.0,"no clods on pavement")
    check(lab._mud_strength("Dirt",6.4,0.0,1.0,false)==0.0,"no clods in air")
    check(lab._mud_strength("Dirt",6.4,6.3,1.0,true)==0.0,"rolling without slip kicks up no mud")
    check(lab._mud_strength("Dirt",6.4,0.0,0.0,true)==0.0,"coasting without drive does not spray")
    check(lab._mud_strength("Dirt",6.4,0.0,1.0,true)>0.6,"loose ground and overspin produce spray")
    # Dry road: the wheel raises dust (vehicle_fx.gd) and no clods. Without the dust the clods are there as well.
    await _spin_one(57.0)
    var dust: RefCounted = lab.vehicle_fx.dust
    if dust!=null: check(lab.mud_fx.active_count==0 and dust.alive()>0,"on the dry road a spinning wheel raises dust, no clods")
    else: check(lab.mud_fx.active_count>0,"--gfx-disable=dust: clods on the dry road too")
    # The wet ruts of the same road.
    var z := 100.0
    var where: Vector3 = lab.course.point_at(z)
    await _spin_one(z)
    var driven: Wheel = ride.rear_left_wheel
    check(driven.is_colliding() and driven.surface_type=="Dirt","test wheel rests on actual loose track")
    check(lab.mud_fx.active_count>0,"spinning driven wheel spawns visible-world particles at its contact")
    check(lab.mud_fx.last_origin.distance_to(driven.last_collision_point)<0.20,"spray starts under the spinning wheel")
    check(lab.mud_fx.last_velocity.y>0.0,"clods launch upwards")
    lab.mud_fx.advance(1.0)
    check(lab.mud_fx.active_count==0,"clods expire, bounded pool cannot accumulate")
    # Keep the body horizontally in place, like being blocked in a rut. Do not prescribe wheel spin.
    lab._teleport(where + Vector3.UP*0.64,lab.course.yaw_at(z))
    ride.axis_lock_linear_x = true
    ride.axis_lock_linear_z = true
    lab.set_mode(2,false)
    await ticks(120)
    var emitted: int = lab.mud_fx.total_spawned
    Input.action_press("Throttle")
    await ticks(280)
    Input.action_release("Throttle")
    check(lab.mud_fx.total_spawned > emitted,"vehicle physics generates mud in 4L when held in a rut")
    ride.axis_lock_linear_x = false
    ride.axis_lock_linear_z = false
    print("ZOOM_MUD failures=",failures)
    quit(int(failures!=0))
