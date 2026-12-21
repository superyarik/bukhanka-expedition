extends SceneTree
var failures := 0
var lab: Node3D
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
func touch(i: int, p: Vector2, down: bool) -> void:
    var e := InputEventScreenTouch.new()
    e.index = i
    e.position = p
    e.pressed = down
    root.push_input(e,true)
func tap(i: int, p: Vector2) -> void:
    touch(i,p,true); await ticks(3)
    touch(i,p,false); await ticks(3)
func _initialize() -> void:
    call_deferred("_probe")
func _probe() -> void:
    lab = load("res://lab.tscn").instantiate()
    root.add_child(lab)
    current_scene = lab
    if not InputMap.has_action("toggle_transmission"):
        check(false,"manual transmission binds user controls")
        quit(1)
        return
    await ticks(150)
    var ride: Vehicle = lab.car
    check(not lab.manual_transmission and ride.current_gear==1,"automatic is default")
    if lab.touch_ui:
        lab._set_touch_menu(true)
        await ticks(3)
        await tap(2,Vector2(470,457))
        check(lab.manual_transmission,"touch Auto/Manual switches to manual")
        lab._set_touch_menu(false)
        await ticks(3)
        check(lab.gear_plus_button.visible and lab.gear_minus_button.visible,"touch gear buttons show with the menu closed")
        touch(0,Vector2(890,450),true)
        await tap(2,Vector2(542,457))
        check(ride.current_gear==2 and ride.throttle_input>0.95,"touch + shifts without releasing gas")
        await tap(2,Vector2(399,457))
        check(ride.current_gear==1,"touch minus shifts down")
        touch(0,Vector2(890,450),false)
        lab.reset_vehicle()
        await ticks(120)
        await tap(2,Vector2(399,457))
        check(ride.current_gear==0,"touch minus selects neutral")
        await tap(2,Vector2(399,457))
        check(ride.current_gear==-1,"touch minus below neutral selects reverse")
        await tap(2,Vector2(542,457))
        check(ride.current_gear==0,"touch plus from reverse selects neutral")
        lab._set_touch_menu(true)
        await ticks(3)
        await tap(2,Vector2(470,457))
        check(not lab.manual_transmission,"touch can return to automatic")
        print("GEAR failures=",failures)
        quit(int(failures!=0))
        return
    await push("gear_up")
    check(ride.current_gear==1,"gear key does not accidentally change automatic")
    await push("toggle_transmission")
    check(lab.manual_transmission and ride.current_gear==1,"manual takes over current gear")
    for g in range(2,7):
        await push("gear_up")
        check(ride.current_gear==mini(g,5),"manual upshift step %d" % g)
    await ticks(70)
    check(ride.current_gear==5,"manual does not automatically downshift at rest")
    for g in range(4,-2,-1):
        await push("gear_down")
        check(ride.current_gear==g,"manual downshift step %d" % g)
    await push("gear_down")
    check(ride.current_gear==-1,"R is the bottom of the shift ladder")
    await push("gear_up")
    check(ride.current_gear==0,"upshift from reverse selects neutral, not first")
    ride.linear_velocity = -ride.global_basis.z * 11.0
    lab._manual_shift(-1)
    check(not lab.reverse and lab.gear_forward==0,"reverse rejected from N while rolling forward")
    ride.linear_velocity = ride.global_basis.z * 8.0
    lab._manual_shift(1)
    check(lab.gear_forward==0,"first rejected from N while rolling backward")
    ride.linear_velocity = Vector3.ZERO
    var before: Vector3 = ride.position
    var rpm_before: float = ride.motor_rpm
    Input.action_press("Throttle")
    await ticks(140)
    check(ride.motor_rpm>rpm_before+350.0 and ride.position.distance_to(before)<0.70,"neutral revs motor without drive torque")
    check(lab.tach_fill.size.x>20.0 and "об/мин" in lab.tach_text.text,"compact tach reacts to live RPM")
    Input.action_release("Throttle")
    await push("gear_up")
    check(ride.current_gear==1,"neutral can engage first")
    check(lab.set_mode(2),"select 4L while stationary")
    await push("gear_up")
    check(ride.current_gear==2,"manual upshift also works in low range")
    await push("reverse_car")
    check(ride.current_gear==-1,"reverse remains its own control")
    await push("gear_up")
    check(ride.current_gear==0,"upshift from direct reverse shortcut still stops at neutral")
    await push("toggle_transmission")
    check(not lab.manual_transmission and ride.current_gear==1,"returning to automatic restores low range first")
    lab.reset_vehicle()
    await ticks(85)
    await push("toggle_transmission")
    var drive_start := ride.global_position
    Input.action_press("Throttle")
    await ticks(280)
    await push("gear_up")
    check(ride.current_gear==2 and ride.global_position.distance_to(drive_start)>1.5,"actual drive and shift up with gas held")
    Input.action_release("Throttle")
    ride.linear_velocity = -ride.global_basis.z * 22.0
    lab._manual_shift(-1)
    check(lab.gear_forward==2,"lower gear rejected above its RPM limit")
    lab.reset_vehicle()
    print("GEAR failures=",failures)
    quit(int(failures!=0))
