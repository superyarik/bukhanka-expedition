extends SceneTree

var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, label: String) -> void:
    print(("PASS " if yes else "FAIL ") + label)
    failures += int(not yes)

func ticks(n: int) -> void:
    for frame in n:
        await physics_frame

func ground(p: Vector3, size: Vector3, pitch := 0.0) -> void:
    var node := StaticBody3D.new()
    var col := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = size
    col.shape = shape
    node.add_child(col)
    node.position = p
    node.rotation.x = pitch
    node.add_to_group("Road")
    root.add_child(node)

func tire(v: Vehicle, x: float, z: float) -> Wheel:
    var wheel := Wheel.new()
    wheel.position = Vector3(x,0,z)
    wheel.collision_mask = 1
    v.add_child(wheel)
    wheel.wheel_node = Node3D.new()
    wheel.add_child(wheel.wheel_node)
    return wheel

func make_van() -> Vehicle:
    var v := Vehicle.new()
    v.collision_layer = 2
    v.collision_mask = 1
    v.position.y = .63
    v.automatic_transmission = false
    v.vehicle_mass = 1930
    v.max_torque = 218
    v.max_rpm = 4700
    v.idle_rpm = 800
    v.front_tire_radius = .36
    v.rear_tire_radius = .36
    v.front_spring_length = .25
    v.rear_spring_length = .25
    v.torque_curve = Curve.new()
    v.torque_curve.add_point(Vector2(0,0.65))
    v.torque_curve.add_point(Vector2(1,0.70))
    v.front_left_wheel = tire(v,-.74,-1.15)
    v.front_right_wheel = tire(v,.74,-1.15)
    v.rear_left_wheel = tire(v,-.74,1.15)
    v.rear_right_wheel = tire(v,.74,1.15)
    var col := CollisionShape3D.new()
    var frame := BoxShape3D.new()
    frame.size=Vector3(1.86,1.57,4.13)
    col.shape=frame
    col.position.y=0.94
    v.add_child(col)
    root.add_child(v)
    v.current_gear = 1
    v.requested_gear = 1
    return v

func reset(v: Vehicle,p: Vector3) -> void:
    v.global_transform=Transform3D(Basis.IDENTITY,p)
    PhysicsServer3D.body_set_state(v.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,v.global_transform)
    v.linear_velocity=Vector3.ZERO
    v.angular_velocity=Vector3.ZERO
    v.previous_global_position=p
    v.local_velocity=Vector3.ZERO
    v.sleeping=false
    for w in v.wheel_array:
        w.previous_global_position=w.global_position
        w.spin=0
        w.force_vector=Vector2.ZERO

func _probe() -> void:
    ground(Vector3(0,-0.5,-30),Vector3(200,1,260))
    # Offset raised ledges under alternating tracks. The rig must actually
    # ride across them and let the individual wheel compression differ.
    ground(Vector3(11.02,.08,-13.1),Vector3(.84,.16,2.1))
    ground(Vector3(12.98,.055,-15.0),Vector3(.84,.11,2.0))
    ground(Vector3(0,.84,-23),Vector3(11,.25,10),atan(.20))
    ground(Vector3(0,1.69,-36),Vector3(11,.25,16))
    var v := make_van()
    if not v.has_method("set_eight_by_eight"):
        check(false,"8×8 functional vehicle API exists")
        quit(1)
        return
    var stock := v.wheel_array.duplicate()
    var stock_axles := v.axles.duplicate()
    var stock_mass := v.mass
    var stock_tire_settings := Vector3(stock[0].tire_radius,stock[0].tire_width,stock[0].steering_ratio)
    var stock_drive := v.drive_wheels.duplicate()
    await ticks(100)
    v.set_eight_by_eight(0)
    await ticks(75)
    check(v.wheel_array.size()==8 and v.axles.size()==4 and v.drive_wheels.size()==8,"four genuine axles, eight driven Wheel instances")
    check(v.wheel_array.all(func(w: Wheel) -> bool: return w.is_colliding() and w.spring_force > 700.0),"all eight tires carry load on flat ground")
    var eight_nodes := v.wheel_array.duplicate()
    var van_mass := v.mass
    check(stock.all(func(w: Wheel) -> bool: return not w.enabled and not w.wheel_node.visible),"stock tires disabled and hidden during 8×8")
    var count_driving := 0
    v.throttle_input=.40
    for i in 270:
        await physics_frame
        var now := 0
        for w in v.drive_wheels:
            now += int(w.is_colliding() and w.force_vector.y<-80.0 and w.spin>0.4)
        count_driving=maxi(count_driving,now)
    print("driving ",v.global_position," speed ",v.linear_velocity," wheel thrust count ",count_driving)
    check(v.global_position.z < -2.0 and count_driving>4,"eight-by-eight advances while more than four wheels generate longitudinal thrust")
    check(v.wheel_array.all(func(w: Wheel)-> bool: return absf(w.rotation.y)<0.001), "all tires keep fixed steering angles")
    v.throttle_input=0
    v.brake_input=1
    await ticks(170)
    v.brake_input=0
    v.steering_input=1
    var initial_yaw:=v.rotation.y
    await ticks(220)
    print("pivot delta ",wrapf(v.rotation.y-initial_yaw,-PI,PI)," velocity ",v.linear_velocity)
    check(wrapf(v.rotation.y-initial_yaw,-PI,PI)>.30,"left skid steer yaws correctly without angle steering")
    v.steering_input=0
    v.brake_input=1
    reset(v,Vector3(0,.66,-15.0))
    await ticks(120)
    v.brake_input=0
    v.throttle_input=.45
    var max_supported:=0
    for i in 720:
        await physics_frame
        if v.global_position.z < -19 and v.global_position.y > 0.85:
            var bearing := 0
            for w in v.wheel_array:
                bearing += int(w.is_colliding() and w.spring_force > 180.0)
            max_supported=maxi(max_supported,bearing)
        if v.global_position.z < -25:
            break
    print("crawl ",v.global_position," max loaded ",max_supported)
    check(v.global_position.z < -23.8 and v.global_position.y > 1.65 and max_supported>4,"eight tires independently crawl uphill under physical load")
    v.throttle_input=0
    v.brake_input=1
    reset(v,Vector3(12,.66,-8))
    await ticks(120)
    v.brake_input=0
    v.throttle_input=.30
    var best_gap:=0.0
    for i in 740:
        await physics_frame
        for axle in v.axles:
            if axle.wheels[0].spring_force > 180.0 and axle.wheels[1].spring_force > 180.0:
                best_gap=maxf(best_gap,absf(axle.wheels[0].spring_current_length-axle.wheels[1].spring_current_length))
        if v.global_position.z < -17.5:
            break
    print("rough ",v.global_position," paired suspension gap ",best_gap)
    check(v.global_position.z < -17.5 and best_gap > .055,"staggered ledges are crossed with visible independent compliance")
    v.throttle_input=0
    v.brake_input=1
    reset(v,Vector3(27,.66,20))
    await ticks(120)
    v.brake_input=0
    v.throttle_input=1
    await ticks(800)
    print("board speed cap ",v.linear_velocity.length())
    check(v.linear_velocity.length()>6.2 and v.linear_velocity.length()<10.5,"full board demand stays at low 8×8 trail speed")
    v.brake_input=1
    await ticks(320)
    check(v.linear_velocity.length()<0.45,"working service brake overrides drive at trail speed")
    v.throttle_input=0
    reset(v,Vector3(0,.66,0))
    v.set_eight_by_eight(1)
    await ticks(120)
    check(v.wheel_array==eight_nodes and v.mass<van_mass and v.mass>stock_mass,"flatbed keeps the same eight-wheel pool with distinct donor weight")
    v.set_eight_by_eight(-1)
    await ticks(120)
    check(v.wheel_array==stock and v.axles==stock_axles and v.drive_wheels==stock_drive and v.mass==stock_mass,
        "4x4 restores original wheel/axle objects and mass")
    check(eight_nodes.all(func(w: Wheel) -> bool: return not w.enabled and not w.wheel_node.visible),"8×8 tires stay pooled and disabled in stock mode")
    check(Vector3(stock[0].tire_radius,stock[0].tire_width,stock[0].steering_ratio)==stock_tire_settings
        and v.get_wheel_contact_count()==4,"original tires and four restored real contacts")
    quit(int(failures!=0))
