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
    Input.action_press(action)
    await ticks(2)
    Input.action_release(action)
    await ticks(2)

func hitch(rig: Node, trailer: RigidBody3D) -> void:
    var drawbar: Vector3 = rig.tongue(trailer)
    var forward: Vector3 = trailer.global_basis.z
    var position := drawbar + forward * absf(rig.hitch_offset().z)
    position.y = lab.course.sample(position.x,position.z) + 0.62
    lab._teleport(position,atan2(-forward.x,-forward.z))
    await ticks(110)
    await press("trailer_hitch")

func _run() -> void:
    lab = load("res://lab.tscn").instantiate()
    lab._setup_actions()
    root.add_child(lab)
    current_scene = lab
    await ticks(20)
    var rig = lab.get_node_or_null("TrailerRig")
    check(rig != null and rig.trailers.size() == 4,"rig with four trailers")
    if rig == null or rig.trailers.size() != 4:
        quit(1)
        return
    for kind in 4:
        var t: RigidBody3D = rig.trailers[kind]
        var lamp_set := t.get_node_or_null("TrailerLamps")
        check(lamp_set != null and lamp_set.has_method("mirror"),"trailer "+str(kind)+" has TrailerLamps")
        if lamp_set == null:
            continue
        var glass := lamp_set.find_children("*","MeshInstance3D",true,false)
        check(glass.size() == 6,"trailer "+str(kind)+" has four corner panes, a fog and a reversing lamp")
        var rear := 1.0e9
        for m in t.find_children("*","MeshInstance3D",true,false):
            if lamp_set.is_ancestor_of(m) or t.get_node_or_null("SportsCar") != null and t.get_node("SportsCar").is_ancestor_of(m):
                continue
            if m.get_parent() != t and not str(m.get_parent().name).begins_with("TrailerFrame"):
                continue
            rear = minf(rear,(t.global_transform.affine_inverse()*m.global_transform*m.get_aabb()).position.z)
        var behind := true
        for g: MeshInstance3D in glass:
            if t.to_local(g.global_position).z > rear + 0.001:
                behind = false
        check(behind,"trailer "+str(kind)+" panes sit at or behind the frame rear edge")
        check(lamp_set.energy("tail_l") == 0.0 and lamp_set.energy("blinker_r") == 0.0,"trailer "+str(kind)+" starts dark")
    var moto: RigidBody3D = rig.trailers[0]
    await hitch(rig,moto)
    check(rig.attached == moto,"hitch motorcycle trailer")
    var lamp_set = moto.get_node("TrailerLamps")
    await ticks(10)
    check(lamp_set.energy("tail_l") > 0.5 and lamp_set.energy("tail_r") > 0.5 and lamp_set.energy("tail_l") < 1.0,"running tail lamps mirror the van")
    Input.action_press("Brakes")
    await ticks(15)
    check(lamp_set.energy("tail_l") > 2.0 and lamp_set.energy("tail_r") > 2.0,"brake lights on both sides")
    Input.action_release("Brakes")
    await ticks(40)
    Input.action_press("Steer Left")
    var seen_l := 0.0
    var seen_r := 0.0
    for i in 130:
        await physics_frame
        seen_l = maxf(seen_l,lamp_set.energy("blinker_l"))
        seen_r = maxf(seen_r,lamp_set.energy("blinker_r"))
    Input.action_release("Steer Left")
    check(seen_l > 2.0 and seen_r == 0.0,"left turn blinks only the left side")
    var left_side: float = lab.car.to_local(lamp_set.pane_position("blinker_l")).x
    check(left_side < 0.0,"left pane is on the driver's left")
    await ticks(120)
    await press("toggle_lights")
    await ticks(10)
    check(lamp_set.energy("tail_l") == 0.0 and lamp_set.energy("tail_r") == 0.0,"light off turns tail lamps off")
    Input.action_press("Brakes")
    await ticks(15)
    check(lamp_set.energy("tail_l") > 2.0,"brake still lights with light off")
    Input.action_release("Brakes")
    await press("toggle_lights")
    await ticks(10)
    await press("toggle_fog")
    await ticks(10)
    check(lamp_set.energy("fog") > 1.0 and lamp_set.energy("tail_l") == lamp_set.energy("tail_r"),"rear fog is its own lamp, the stop lamps stay equal")
    for kind in 4:
        var set_: Node3D = rig.trailers[kind].get_node("TrailerLamps")
        var fog_x: float = set_.panes["fog"].position.x
        var gap: float = set_.panes["tail_l"].position.x-fog_x-0.18
        check(gap > 0.05 and fog_x > 0.0,"trailer %d: fog lamp stands apart from the stop lamp, left of the middle (gap %.2f)" % [kind,gap])
        check(is_equal_approx(set_.panes["reverse"].position.x,-fog_x),"trailer %d: reversing lamp mirrors the fog lamp on the right" % kind)
    check(lamp_set.energy("reverse") == 0.0,"reversing lamp is dark in forward gear")
    Input.action_press("drive_backward")
    var backing := 0.0
    for i in 90:
        await physics_frame
        backing = maxf(backing,lamp_set.energy("reverse"))
    check(backing > 1.5,"reversing lights the white lamp")
    Input.action_release("drive_backward")
    Input.action_press("Throttle")
    await ticks(90)
    Input.action_release("Throttle")
    check(lamp_set.energy("reverse") == 0.0,"driving forward turns it off")
    Input.action_press("Brakes")
    await ticks(90)
    Input.action_release("Brakes")
    await press("toggle_fog")
    await press("trailer_hitch")
    await ticks(10)
    check(rig.attached == null,"detached")
    check(lamp_set.energy("fog") == 0.0 and lamp_set.energy("tail_l") == 0.0 and lamp_set.energy("tail_r") == 0.0 and lamp_set.energy("blinker_l") == 0.0,"detached lamps dark")
    Input.action_press("Brakes")
    await ticks(10)
    check(lamp_set.energy("tail_l") == 0.0,"detached trailer ignores brake")
    Input.action_release("Brakes")
    await press("trailer_hitch")
    await ticks(10)
    check(rig.attached == moto and lamp_set.energy("tail_l") > 0.5,"re-hitch mirrors the van again")
    lab.queue_free()
    await process_frame
    quit(int(failures>0))
