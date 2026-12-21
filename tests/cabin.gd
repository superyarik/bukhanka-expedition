extends SceneTree
var failures := 0
func _initialize() -> void:
    call_deferred("_probe")
func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    failures += int(not ok)
func ticks(n: int) -> void:
    for i in n:
        await physics_frame
func _probe() -> void:
    var lab = load("res://lab.tscn").instantiate()
    root.add_child(lab)
    current_scene = lab
    await ticks(140)
    var art: Node3D = lab.car.get_node("ArtBody")
    var windows := 0
    var translucent := 0
    for node in art.find_children("*","MeshInstance3D",true,false):
        var obj := node as MeshInstance3D
        for i in obj.mesh.get_surface_count():
            var mat := obj.get_active_material(i) as StandardMaterial3D
            if mat != null and mat.resource_name.begins_with("Clear glazing"):
                windows += 1
                if mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and mat.albedo_color.a < .24 and mat.cull_mode == BaseMaterial3D.CULL_DISABLED:
                    translucent += 1
    check(windows >= 1 and windows == translucent,"double-sided transparent automotive glass")
    var shark: Node3D = art.get_node_or_null("PlushShark")
    check(shark != null and shark.visible,"plush installed in the playable van")
    check(lab.has_method("_cycle_camera"),"driver and rear cabin views wired")
    if shark != null and lab.has_method("_cycle_camera"):
        var home: Vector3 = shark.position
        var ride: Vehicle = lab.car
        ride.freeze = true
        var prev: Transform3D = ride.global_transform
        for i in 28:
            var t := (i+1)/120.0
            ride.global_position = prev.origin + prev.basis * Vector3(3.1*t*t,0,-2.5*t*t)
            await ticks(1)
        check(shark.position.x < home.x-.035 and shark.position.z > home.z+.018,"inertia opposes real chassis displacement")
        for i in 65:
            var t := (i+29)/120.0
            ride.global_position = prev.origin + prev.basis * Vector3(3.1*t*t,0,-2.5*t*t)
            await ticks(1)
        check(absf(shark.position.x-home.x) <= .391 and absf(shark.position.z-home.z) <= .301,"plush stays on bench")
        await ticks(420)
        check(shark.position.distance_to(home) < .024,"damped plush returns to rest")
        ride.freeze = false
        lab._teleport(prev.origin,PI)
        check(shark.position.distance_to(Vector3(0,1.013,1.18)) < .002,"recovery resets the plush without a jump")
        lab._cycle_camera()
        lab._cycle_camera()
        lab._cycle_camera()
        await ticks(8)
        var camera: Camera3D = lab.chase
        var inside := art.to_local(camera.global_position)
        check(lab.camera_mode == 4 and inside.x < -.25 and inside.z > -1.65 and inside.z < -1.02,"driver camera sits inside on left")
        lab._cycle_camera()
        await ticks(8)
        check(lab.camera_mode == 5 and (-camera.global_basis.z).dot(art.global_basis.z) > .84,"look behind faces the bench")
        await ticks(100)
        Input.action_press("Throttle")
        var moving_start: Vector3 = ride.position
        var max_plush := 0.0
        for _i in range(12):
            await ticks(20)
            max_plush = maxf(max_plush,shark.position.distance_to(Vector3(0,1.013,1.18)))
        Input.action_release("Throttle")
        check(ride.position.distance_to(moving_start) > 1.0 and max_plush > .025,"driving with throttle moves both van and plush")
        lab.flight.start()
        await ticks(70)
        check(shark.get_parent() == art and shark.position.is_finite(),"shark follows banked cabin in flight")
    print("CABIN failures=",failures)
    quit(0 if failures==0 else 1)
