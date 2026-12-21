extends SceneTree
var game: Node3D
var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func _probe() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    var course: Node = game.course
    var pois: Array = course.exploration_places()
    check(pois.any(func(site: Dictionary) -> bool: return site.id == "climb"),"clay climb discoverable on free-roam map")
    var car: Vehicle = game.car
    var x := -344.0
    var z := 538.0
    game._teleport(Vector3(x,course.sample(x,z)+0.65,z),PI)
    await ticks(75)
    var wheels: Dictionary = {}
    for w: Wheel in car.wheel_array:
        if w.is_colliding():
            wheels[w.surface_type] = w.current_cof
    print("MIXED ",wheels)
    check(wheels.has("WetClay") and wheels.has("Gravel"),"left and right wheels read different materials on the SAME terrain")
    check(float(wheels.get("Gravel",0.0))>float(wheels.get("WetClay",1.0))*1.38,"gravel applies more actual tire friction than wet clay")
    game._teleport(Vector3(x+5.9,course.sample(x+5.9,558.0)+0.65,558.0),PI)
    await ticks(35)
    check(car.wheel_array.any(func(w: Wheel) -> bool: return w.is_colliding() and w.surface_type == "Rock"),"stone shoulder is a third real contact profile")
    game._teleport(course.point_at(11.0)+Vector3.UP*0.65,PI)
    await ticks(35)
    check(car.wheel_array.all(func(w: Wheel) -> bool: return w.is_colliding() and w.surface_type == "Road"),"road restores standard grip outside the new area")
    var cross_x := x-0.79
    var low := samples(cross_x,542.0)
    var high := samples(x-1.42,542.0)
    check(high-low>0.08 and high-low<0.24,"rut has a physical sidewall, not only a texture")
    var results: Array[Vector2] = []
    for mode in [0,2]:
        game.set_mode(mode,false)
        var start := 535.0
        game._teleport(Vector3(x,course.sample(x,start)+0.65,start),PI)
        await ticks(75)
        var progress := 0.0
        var overspin := 0.0
        Input.action_press("Throttle")
        for i in 1560:
            await physics_frame
            # Same light line correction on both drivetrains; neither one is teleported or guided by forces.
            var forward := -car.global_basis.z
            var target := atan2((x-car.position.x)*0.45,1.0)
            var aim := atan2(forward.x,forward.z)
            var adjust := wrapf(target-aim,-PI,PI)
            Input.action_release("Steer Left")
            Input.action_release("Steer Right")
            if absf(adjust)>0.035:
                Input.action_press("Steer Left" if adjust>0.0 else "Steer Right",clampf(absf(adjust)*1.6,0.0,0.70))
            progress = maxf(progress,car.position.z-start)
            for w: Wheel in car.drive_wheels:
                if w.surface_type == "WetClay" and w.is_colliding():
                    overspin=maxf(overspin,absf(w.spin*w.tire_radius)-absf(w.local_velocity.z))
            if i%240==0:
                print("CLIMB ",mode," ",i," p=",car.position," v=",car.linear_velocity)
            if progress>32.0: break
            if absf(car.position.x-x)>6.0: break
        Input.action_release("Throttle")
        Input.action_release("Steer Left")
        Input.action_release("Steer Right")
        results.append(Vector2(progress,overspin))
    print("CLIMB 2H/4L progress and slip ",results)
    check(results[0].y>0.75,"2H visibly spins on wet clay")
    check(results[1].x>31.5 and results[1].x>results[0].x+3.0,"4L clears the climb and progresses further than 2H")
    quit(int(failures!=0))

func samples(x: float,z: float) -> float:
    var q := PhysicsRayQueryParameters3D.create(Vector3(x,100,z),Vector3(x,-100,z),1)
    var hit := game.get_world_3d().direct_space_state.intersect_ray(q)
    return hit.position.y if not hit.is_empty() else -100.0
