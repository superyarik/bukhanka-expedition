extends SceneTree
var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    if ok:
        print("PASS ",label)
    else:
        failures += 1
        printerr("FAIL ",label)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func _probe() -> void:
    var lab = load("res://lab.tscn").instantiate()
    root.add_child(lab)
    current_scene = lab
    await ticks(140)
    check(lab.free_mode and lab.world_bounds.size.x>=1300.0,"large terrain, free mode default")
    check(lab.run.done == 0 and is_zero_approx(lab.run.elapsed),"clock inactive by default")
    var points := [Vector2(-230,-170), Vector2(210,-125), Vector2(367,320), Vector2(-270,540), Vector2(88,650)]
    for p: Vector2 in points:
        var by := Vector3(p.x,lab.course.sample(p.x,p.y)+0.68,p.y)
        lab._teleport(by,PI)
        await ticks(145)
        check(lab.car.get_wheel_contact_count()>=3 and lab.car.position.distance_to(by)<5.0,"off-route ground exists at "+str(p))
    var before: Vector3 = lab.car.position
    lab.set_mode(2)
    Input.action_press("Throttle")
    var farthest := 0.0
    for i in 560:
        await physics_frame
        farthest = maxf(farthest,lab.car.position.distance_to(before))
    Input.action_release("Throttle")
    check(farthest > 5.0 and absf(lab.car.position.x)>55.0,"car actually drives away from marked route")
    check(lab.run.done==0 and is_zero_approx(lab.run.elapsed),"no gates and no countdown during free drive")
    check(lab.car.global_position.is_finite(),"finite vehicle transform")
    lab._new_run()
    await ticks(54)
    check(not lab.free_mode and lab.run.done==0 and lab.gate_marks[0].visible,"expedition is optional and its gates activate")
    lab._open_world()
    await ticks(28)
    check(lab.free_mode and not lab.gate_marks[0].visible,"returns to free roam and hides gates")
    quit(1 if failures else 0)
