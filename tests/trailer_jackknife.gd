extends SceneTree
## Hard reverse with full steering lock must not launch the van and trailer or open the drawbar.
## Before 0.25.5 the light trailers bounced off the joint's yaw stop, flew several metres
## and landed apart while the joint kept them moving together at a fixed offset.
var failures := 0
var lab: Node3D

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func height(body: Node3D) -> float:
    return body.global_position.y - lab.course.sample(body.global_position.x,body.global_position.z)

func _run() -> void:
    lab = load("res://lab.tscn").instantiate()
    lab._setup_actions()
    root.add_child(lab)
    current_scene = lab
    await ticks(20)
    var rig = lab.get_node("TrailerRig")
    # kind, seconds of straight reverse before full lock, steering action
    var cases := [[0,1.5,"Steer Left"],[2,1.5,"Steer Left"],[0,3.0,"Steer Left"],[0,5.0,"Steer Left"],[0,3.0,"Steer Right"],[3,3.0,"Steer Left"]]
    for c in cases:
        var kind: int = c[0]
        var trailer: RigidBody3D = rig.trailers[kind]
        if rig.attached != null:
            rig.detach()
        var forward: Vector3 = trailer.global_basis.z
        var position: Vector3 = rig.tongue(trailer) + forward*absf(rig.hitch_offset().z)
        position.y = lab.course.sample(position.x,position.z) + 0.62
        lab._teleport(position,atan2(-forward.x,-forward.z))
        await ticks(110)
        Input.action_press("trailer_hitch")
        await ticks(2)
        Input.action_release("trailer_hitch")
        await ticks(2)
        var label := "%s, %.1f s straight, %s" % [rig.title(trailer),c[1],c[2]]
        if rig.attached != trailer:
            check(false,"hitch "+label)
            continue
        Input.action_press("Throttle")
        await ticks(240)
        Input.action_release("Throttle")
        Input.action_press("Brakes")
        await ticks(120)
        Input.action_release("Brakes")
        Input.action_press("drive_backward")
        await ticks(int(c[1]*Engine.physics_ticks_per_second))
        Input.action_press(c[2])
        var worst_lift := 0.0
        var worst_gap := 0.0
        for i in 6*Engine.physics_ticks_per_second:
            await physics_frame
            worst_lift = maxf(worst_lift,maxf(height(lab.car)-0.48,height(trailer)-0.60))
            worst_gap = maxf(worst_gap,rig.tongue(trailer).distance_to(rig.ball()))
        Input.action_release(c[2])
        Input.action_release("drive_backward")
        Input.action_press("Brakes")
        await ticks(240)
        Input.action_release("Brakes")
        var settled_gap: float = rig.tongue(trailer).distance_to(rig.ball())
        check(worst_lift<0.6,"no launch: %s (lift %.2f m)" % [label,worst_lift])
        check(worst_gap<0.25,"drawbar stays on the ball: %s (gap %.2f m)" % [label,worst_gap])
        check(settled_gap<0.05,"drawbar closes after the manoeuvre: %s (gap %.2f m)" % [label,settled_gap])
    print("TRAILER_JACKKNIFE failures=",failures)
    quit(1 if failures else 0)
