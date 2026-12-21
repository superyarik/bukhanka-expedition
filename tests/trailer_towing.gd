extends SceneTree
var lab: Node3D
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func press(action: String) -> void:
    if action == "trailer_hitch" and lab.touch_ui:
        for down: bool in [true,false]:
            var event := InputEventScreenTouch.new()
            event.index = 4
            event.position = Vector2(734.5,246)
            event.pressed = down
            root.push_input(event,true)
            await ticks(5)
        return
    Input.action_press(action)
    await ticks(2)
    Input.action_release(action)
    await ticks(2)

func _run() -> void:
    lab = load("res://lab.tscn").instantiate()
    lab._setup_actions()
    if not InputMap.has_action("trailer_hitch"):
        check(false, "trailer hitch binds real player input")
        lab.free()
        quit(1)
        return
    root.add_child(lab)
    current_scene = lab
    await ticks(20)
    var rig = lab.get_node_or_null("TrailerRig")
    check(rig != null, "free roam includes a trailer yard and tow rig")
    if rig == null:
        quit(1)
        return
    check(rig.trailers.size() == 4, "four distinct rigs and payloads")
    if rig.trailers.size() != 4:
        quit(1)
        return
    var layout = load("res://trailer_layout.gd")
    var drift = load("res://drift_layout.gd")
    check(layout.PAD.size.x >= drift.PAD.size.x and layout.PAD.size.y >= drift.PAD.size.y, "parking yard no smaller than drift")
    var yard := Vector3(layout.CENTER.x, layout.ELEVATION, layout.CENTER.y)
    lab._teleport(yard+Vector3(0,0.64,-12),PI)
    await ticks(100)
    await press("trailer_hitch")
    check(rig.attached == null,"can't attach from a distance")
    var carrier: RigidBody3D = rig.trailers[3]
    check(rig.title(carrier).contains("Спорткар") and carrier.get_node_or_null("SportsCar") != null,"fourth trailer carries the sports car")
    check(rig.tyre_hubs[carrier].size() == 4 and carrier.mass > rig.trailers[1].mass,"heavy tandem car transporter")
    for kind in rig.trailers.size():
        var trailer: RigidBody3D = rig.trailers[kind]
        var drawbar: Vector3 = rig.tongue(trailer)
        var forward: Vector3 = trailer.global_basis.z
        var position := drawbar + forward * absf(rig.hitch_offset().z)
        position.y = lab.course.sample(position.x,position.z) + 0.62
        var heading := atan2(-forward.x,-forward.z)
        lab._teleport(position,heading)
        await ticks(110)
        await press("trailer_hitch")
        check(rig.attached == trailer, "couple parked variant "+str(kind))
        if rig.attached != trailer:
            continue
        var start := trailer.global_position
        var vstart: Vector3 = lab.car.global_position
        Input.action_press("Throttle")
        await ticks(550 if kind==3 else 320)
        Input.action_release("Throttle")
        var moved := (trailer.global_position-start).dot(forward)
        print("TOW forward=",moved," car=",lab.car.global_position.distance_to(vstart)," error=",rig.tongue(trailer).distance_to(rig.ball()))
        check(moved > 3.0 and rig.tongue(trailer).distance_to(rig.ball()) < 0.36,"real trailer rolls and drawbar stays coupled "+str(kind))
        Input.action_press("Brakes")
        await ticks(60)
        print("BRAKE first=",lab.car.linear_velocity," brake=",lab.car.brake_input," contacts=",lab.car.get_wheel_contact_count()," pos=",lab.car.global_position)
        for t in 360:
            if lab.car.linear_velocity.length()<0.30:
                break
            await physics_frame
        print("BRAKE final=",lab.car.linear_velocity," brake=",lab.car.brake_input," contacts=",lab.car.get_wheel_contact_count())
        check(lab.car.linear_velocity.length()<0.65, "rig can stop")
        if kind == 0:
            await press("toggle_flight")
            check(not lab.flight.active, "flight cannot launch with trailer")
            Input.action_release("Brakes")
            var nose := trailer.global_basis.z
            var pre := trailer.global_position
            Input.action_press("drive_backward")
            await ticks(270)
            Input.action_press("Steer Left")
            await ticks(145)
            Input.action_release("Steer Left")
            Input.action_release("drive_backward")
            print("TOW reverse=", (trailer.global_position-pre).dot(nose), " articulation=",trailer.global_basis.z.angle_to(-lab.car.global_basis.z))
            var articulation := trailer.global_basis.z.angle_to(-lab.car.global_basis.z)
            check((trailer.global_position-pre).dot(nose)<-1.0 and articulation>0.08,"reverse parking actually articulates the trailer")
            check(articulation<1.53,"tight reverse doesn't fold the drawbar through the van")
            Input.action_press("Brakes")
            await ticks(60)
            for t in 340:
                if lab.car.linear_velocity.length()<0.30:
                    break
                await physics_frame
        var left := trailer.global_transform
        print("DETACH pre speed=",lab.car.linear_velocity.length()," gear=",lab.car.current_gear)
        await press("trailer_hitch")
        if rig.attached != null:
            print("DETACH refused: ",lab.message.text)
        check(rig.attached == null and trailer.freeze,"detach leaves it in the world")
        check(trailer.global_position.distance_to(left.origin)<0.3,"detach does not snap to original stall")
        await press("trailer_hitch")
        check(rig.attached == trailer,"re-hitch at the same spot")
        Input.action_release("Brakes")
        lab._teleport(yard+Vector3(-22,0.62,-12),PI)
        await ticks(10)
        check(rig.attached == null and trailer.global_position.distance_to(left.origin)<0.35,"recovery leaves detached trailer at actual location")
    check(lab.course.exploration_places().any(func(p: Dictionary) -> bool: return p.id == "trailer_yard"),"trailer yard is a map destination")
    var parked: RigidBody3D = rig.trailers[3]
    var offsite := Vector3(226.0,0.0,306.0)
    offsite.y = lab.course.sample(offsite.x,offsite.z)+0.58
    parked.global_transform = Transform3D(Basis.IDENTITY,offsite)
    PhysicsServer3D.body_set_state(parked.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,parked.global_transform)
    for variant in [0,1]:
        lab._set_eight_variant(variant)
        var at: Vector3 = rig.tongue(parked)+Vector3.BACK*rig.hitch_offset().z
        at.y = lab.course.sample(at.x,at.z)+0.68
        lab._teleport(at,PI)
        await ticks(120)
        await press("trailer_hitch")
        check(rig.attached == parked, "8×8 "+str(variant)+" couples outside the yard")
        if rig.attached == parked:
            Input.action_press("Throttle")
            var old := parked.global_position
            await ticks(500)
            Input.action_release("Throttle")
            print("8x8 carrier moved=",parked.global_position.distance_to(old)," speed=",lab.car.linear_velocity.length()," contacts=",lab.car.get_wheel_contact_count()," pos=",parked.global_position)
            check(parked.global_position.distance_to(old)>1.0, "8×8 "+str(variant)+" can tow")
            Input.action_press("Brakes")
            await ticks(60)
            for t in 340:
                if lab.car.linear_velocity.length()<0.30:
                    break
                await physics_frame
            await press("trailer_hitch")
            Input.action_release("Brakes")
            check(rig.attached == null and parked.freeze,"detaches outside the yard")
        else:
            print("OFFSITE car=",lab.car.global_position," ball=",rig.ball()," drawbar=",rig.tongue(parked))
    lab.queue_free()
    await process_frame
    quit(int(failures>0))
