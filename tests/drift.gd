extends SceneTree
var game: Node3D
var car: Vehicle
var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, what: String) -> void:
    print(("PASS " if yes else "FAIL ") + what)
    failures += int(not yes)

func ticks(n: int) -> void:
    for frame in n:
        await physics_frame

func park(x: float,z: float) -> void:
    game._teleport(Vector3(x,game.course.sample(x,z)+0.62,z),PI)
    await ticks(85)

func _probe() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    var kit := game.get_node_or_null("DriftKit")
    if kit == null:
        check(false,"drift zone package is wired into the main scene")
        quit(1)
        return
    check(game.course.exploration_places().any(func(site: Dictionary) -> bool: return site.id=="drift"),"drift pad is discoverable on the map")
    var front := car.front_left_wheel
    var stock := Vector4(car.max_torque,car.max_steering_angle,front.spring_length,front.tire_width)
    var stock_pos := front.position
    await park(290,126)
    check(kit.blend==0.0 and not kit.wing.visible,"approach is normal before entering")
    car.linear_velocity = Vector3(0,0,6.0)
    Input.action_press("Throttle",0.60)
    var partial := false
    for i in 560:
        await physics_frame
        partial = partial or (kit.blend > 0.10 and kit.blend < 0.90 and kit.wing.visible and front.wheel_node.scale.x > 1.01 and front.wheel_node.scale.x < 1.29)
        if kit.blend == 1.0: break
    Input.action_release("Throttle")
    print("ENTER ",car.position," blend=",kit.blend)
    check(partial and kit.blend==1.0 and kit.wing.visible,"driving in progressively widens wheels and deploys wing")
    check(front.surface_type=="DriftRoad" and car.max_torque>stock.x*1.35 and car.max_steering_angle>stock.y*1.32 and front.spring_length<stock.z and front.tire_width>stock.w*1.25,"real asphalt contact, engine, front lock and suspension change")
    check(car.rear_left_wheel.drift_lateral_scale<0.7 and front.drift_lateral_scale>1.0,"rear holds less lateral grip than front")
    # Drive a throttle-on turn in the open pad using the actual controls.
    await park(290,164)
    car.linear_velocity = Vector3(0,0,7.0)
    Input.action_press("Throttle")
    Input.action_press("Steer Left",0.64)
    var drift_angle := 0.0
    var yaw_max := 0.0
    var smoke_seen := false
    for i in 365:
        await physics_frame
        if i==64: Input.action_press("Handbrake")
        if i==93: Input.action_release("Handbrake")
        if i==112: Input.action_release("Steer Left")
        if i==128: Input.action_press("Steer Right",0.45)
        if i==235: Input.action_release("Steer Right")
        var forward := -car.global_basis.z
        var velocity := car.linear_velocity
        if velocity.length()>5.5 and forward.dot(velocity)>2.0 and car.get_wheel_contact_count()>=3:
            drift_angle = maxf(drift_angle,absf(rad_to_deg(Vector2(velocity.x,velocity.z).angle_to(Vector2(forward.x,forward.z)))))
        yaw_max = maxf(yaw_max,absf(front.rotation.y))
        smoke_seen = smoke_seen or game.drift_smoke.puffs.any(func(fx: CPUParticles3D) -> bool: return fx.emitting)
    for action: String in ["Throttle","Steer Left","Steer Right","Handbrake"]:
        Input.action_release(action)
    print("SLIDE ",drift_angle," front lock=",rad_to_deg(yaw_max))
    check(drift_angle>=15.0,"player controls can initiate a grounded powerslide")
    check(smoke_seen,"grounded drifting activates smoke at actual rear tires")
    # A billboard that drops the particle scale also draws the unborn particles (scale 0, colour black):
    # a black disc at the wheel for the first 1.5 s of every smoke start.
    check(game.drift_smoke.puffs.all(func(fx: CPUParticles3D) -> bool:
        var sprite: StandardMaterial3D = fx.mesh.surface_get_material(0)
        return sprite.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED and sprite.billboard_keep_scale),"unborn smoke particles stay invisible: the sprite keeps the particle scale")
    check(game.drift_smoke.puffs.all(func(fx: CPUParticles3D) -> bool:
        return fx.scale_amount_min == 1.0 and fx.scale_amount_max == 1.0 and fx.scale_amount_curve == null),"the puffs keep the size they always had on screen")
    await park(290,211)
    car.linear_velocity=Vector3(0,0,8.0)
    Input.action_press("Throttle",0.55)
    for i in 550:
        await physics_frame
        if kit.blend == 0.0: break
    Input.action_release("Throttle")
    check(car.position.z>222.0 and kit.blend==0.0 and not kit.wing.visible,"driving out folds the package away")
    check(Vector4(car.max_torque,car.max_steering_angle,front.spring_length,front.tire_width).is_equal_approx(stock) and front.position.is_equal_approx(stock_pos) and is_equal_approx(front.wheel_node.scale.x,1.0),"leaving restores original engine, angles, suspension and wheels")
    check(not game.drift_smoke.puffs.any(func(fx: CPUParticles3D) -> bool: return fx.emitting),"no new tire smoke outside the zone")
    game.set_mode(2,false)
    var normal_low: float = car.final_drive
    await park(290,185)
    await ticks(85)
    check(kit.active and game.mode==2 and car.final_drive < normal_low and car.front_torque_split<0.24,"drift tuning is temporary even in 4L")
    Input.action_press("toggle_flight")
    await ticks(3)
    Input.action_release("toggle_flight")
    await ticks(135)
    check(game.flight.active and not kit.active and kit.blend==0.0 and not kit.wing.visible and is_equal_approx(car.final_drive,normal_low) and is_equal_approx(car.front_torque_split,0.50),"taking flight over the pad restores the selected drivetrain and retracts the package")
    game.flight.stop()
    await park(290,120)
    check(is_equal_approx(front.wheel_node.scale.x,1.0),"leaving flight does not retain wide drift wheels")
    quit(int(failures!=0))
