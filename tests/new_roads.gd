extends SceneTree
var lab: Node3D
var failures := 0
func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    failures += int(not ok)
func ticks(n: int) -> void:
    for i in n:
        await physics_frame
func _initialize() -> void:
    call_deferred("_probe")
func support(x: float,z: float) -> float:
    var q := PhysicsRayQueryParameters3D.create(Vector3(x,110,z),Vector3(x,-140,z),1)
    var hit := lab.get_world_3d().direct_space_state.intersect_ray(q)
    return hit["position"].y
func drive(goal: Vector2, axis: int, maximum: int, target_speed: float) -> void:
    var ride: Vehicle = lab.car
    for i in maximum:
        await physics_frame
        var p := ride.global_position
        var main := p.x if axis==0 else p.z
        var destination := goal.x if axis==0 else goal.y
        if main >= destination:
            break
        var wish := Vector3(1,0,(goal.y-p.z)*.18) if axis==0 else Vector3((goal.x-p.x)*.18,0,1)
        var forward := -ride.global_basis.z
        var angle := wrapf(atan2(wish.x,wish.z)-atan2(forward.x,forward.z),-PI,PI)
        Input.action_release("Steer Left")
        Input.action_release("Steer Right")
        if absf(angle)>0.045:
            Input.action_press("Steer Left" if angle>0 else "Steer Right",clampf(absf(angle)*1.25,0,0.65))
        var speed := ride.linear_velocity.length()
        var throttle := clampf(0.7+(target_speed-speed)*.32,.19,1.0)
        Input.action_press("Throttle",throttle)
    Input.action_release("Throttle")
    Input.action_release("Steer Left")
    Input.action_release("Steer Right")
func _probe() -> void:
    lab = load("res://lab.tscn").instantiate()
    root.add_child(lab);current_scene=lab
    await ticks(80)
    var ride: Vehicle = lab.car
    lab._teleport(Vector3(-415,support(-415,-91)+.64,-91),-PI*.5)
    lab.set_mode(2,false)
    await ticks(95)
    await drive(Vector2(-388,-91),0,1450,4.0)
    print("STREET actual end=",ride.global_position)
    check(ride.position.x > -389.0 and absf(ride.position.z+91.0)<3.5,"actual drive on town main street")
    lab._teleport(Vector3(148,support(148,24)+.64,24),PI)
    lab.set_mode(2,false)
    await ticks(95)
    await drive(Vector2(148,57),1,1750,3.8)
    print("POLIGON actual end=",ride.global_position)
    check(ride.position.z > 56.0 and absf(ride.position.x-148.0)<3.2,"actual drive over ramp and corrugations")
    print("NEW_ROADS failures=",failures)
    quit(int(failures!=0))
