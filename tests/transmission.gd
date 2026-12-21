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
func forward_speed(v: Vehicle) -> float:
    return v.linear_velocity.dot(-v.global_basis.z)

func make_hill(grade: float) -> Dictionary:
    var body := StaticBody3D.new()
    body.add_to_group("Dirt")
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(40.0,0.5,300.0)
    shape.shape = box
    body.add_child(shape)
    lab.add_child(body)
    body.global_transform = Transform3D(Basis(Vector3.RIGHT,-atan(grade)),Vector3(300.0,600.0,0.0))
    var start: Vector3 = body.global_transform * Vector3(0.0,0.25+0.65,-100.0)
    return {"body": body, "start": start, "basis": body.global_transform.basis * Basis(Vector3.UP,PI)}

## Reverse and back, manual toggled while rolling, evacuation, and a trailer on a hill. Shared by the touch run.
func extra() -> void:
    var ride: Vehicle = lab.car
    lab.set_mode(1,false)
    # Reverse, then forward again.
    lab.manual_transmission = false
    lab.reset_vehicle()
    await ticks(120)
    await push("touch_reverse")
    check(lab.reverse,"reverse selected at rest")
    Input.action_press("touch_throttle")
    await ticks(150)
    check(forward_speed(ride)<-0.5 and ride.current_gear==-1,"automatic reverses (%.2f m/s)" % forward_speed(ride))
    Input.action_release("touch_throttle")
    Input.action_press("Brakes")
    await ticks(240)
    Input.action_release("Brakes")
    check(absf(forward_speed(ride))<0.5,"stopped after reversing (%.2f m/s)" % forward_speed(ride))
    Input.action_press("Throttle")
    await ticks(200)
    check(not lab.reverse and forward_speed(ride)>1.0 and ride.current_gear>=1,"forward drive works after reverse (%.2f m/s, gear %d)" % [forward_speed(ride),ride.current_gear])
    # Manual on and off while rolling, gas held.
    var gear_rolling := ride.current_gear
    await push("toggle_transmission")
    check(lab.manual_transmission and ride.current_gear==gear_rolling and forward_speed(ride)>1.0,"manual takes over the current gear while rolling")
    await ticks(30)
    check(forward_speed(ride)>1.0 and ride.current_gear==gear_rolling,"manual keeps the gear and keeps rolling")
    await push("toggle_transmission")
    check(not lab.manual_transmission and ride.current_gear>=1 and ride.current_gear>=gear_rolling-1,"automatic back while rolling keeps a forward gear (%d)" % ride.current_gear)
    await ticks(60)
    check(forward_speed(ride)>1.0,"still driving after returning to automatic")
    Input.action_release("Throttle")
    # Evacuation and reset return to first.
    lab.gear_forward = 3
    lab._recover()
    await ticks(3)
    check(lab.gear_forward==1 and not lab.reverse and ride.current_gear==1,"evacuation resets to first gear")
    lab.gear_forward = 4
    lab.reverse = true
    lab.reset_vehicle()
    await ticks(3)
    check(lab.gear_forward==1 and not lab.reverse,"reset returns to forward first")
    # Trailer on a hill: no gear hunting.
    for hill_mode in [1,2]:
        lab.set_mode(hill_mode,false)
        var rig = lab.get_node("TrailerRig")
        var hill := make_hill(0.07)
        lab._teleport(hill["start"],PI)
        ride.transform = Transform3D(hill["basis"],hill["start"])
        PhysicsServer3D.body_set_state(ride.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,ride.transform)
        ride.previous_global_position = hill["start"]
        var trailer: RigidBody3D = rig.trailers[1]
        var tbasis: Basis = hill["basis"] * Basis(Vector3.UP,PI)
        var origin: Vector3 = rig.ball() - tbasis * Vector3(0,0,rig.LENGTHS[1])
        trailer.freeze = true
        trailer.global_transform = Transform3D(tbasis,origin)
        PhysicsServer3D.body_set_state(trailer.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,trailer.global_transform)
        Input.action_press("Brakes")
        await ticks(150)
        rig.toggle()
        check(rig.attached==trailer,"trailer coupled on the hill")
        Input.action_release("Brakes")
        Input.action_press("Throttle")
        var shifts: Array = []
        var prev := ride.current_gear
        for i in 2400:
            await physics_frame
            if ride.current_gear != prev:
                shifts.append({"t": float(i)/120.0,"d": signi(ride.current_gear-prev)})
                prev = ride.current_gear
        Input.action_release("Throttle")
        var min_gap := 99.0
        var hunting := false
        for k in range(1,shifts.size()):
            min_gap = minf(min_gap,shifts[k]["t"]-shifts[k-1]["t"])
            if k >= 2 and shifts[k-2]["d"]>0 and shifts[k-1]["d"]<0 and shifts[k]["d"]>0 and shifts[k]["t"]-shifts[k-2]["t"]<3.0:
                hunting = true
        print("TRAILER HILL mode ",hill_mode," shifts: ",shifts.map(func(e: Dictionary) -> String: return "%.2f:%+d" % [e["t"],e["d"]]))
        check(min_gap>=0.7,"trailer on a hill, mode %d: shifts at least 0.7 s apart (%.2f s, %d shifts)" % [hill_mode,min_gap,shifts.size()])
        check(shifts.size()>=1,"trailer on a hill, mode %d: the gearbox shifts at least once (%d)" % [hill_mode,shifts.size()])
        check(not hunting,"trailer on a hill, mode %d: no up-down-up within 3 s" % hill_mode)
        check(forward_speed(ride)>0.5 or ride.global_position.distance_to(hill["start"])>2.0,"trailer on a hill, mode %d: the van moves" % hill_mode)
        rig.detach()
        (hill["body"] as Node).free()
        lab.reset_vehicle()
        await ticks(30)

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
        await extra()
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
    await extra()
    print("GEAR failures=",failures)
    quit(int(failures!=0))
