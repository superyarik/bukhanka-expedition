extends SceneTree
## Both 8x8 shells carry the tow ball at frame height on a visible bracket, and every trailer
## still couples to them with the real hitch key and stays coupled while pulled forward.
const EightArt = preload("res://eight_by_eight_art.gd")
const BALL_RADIUS := 0.047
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

func box_distance(point: Vector3, node: MeshInstance3D) -> float:
    var local := node.global_transform.affine_inverse()*point
    var half := (node.mesh as BoxMesh).size*0.5
    var out := Vector3(maxf(absf(local.x)-half.x,0.0),maxf(absf(local.y)-half.y,0.0),maxf(absf(local.z)-half.z,0.0))
    return out.length()

func world_aabb(node: MeshInstance3D, surface := -1) -> AABB:
    var box := AABB()
    var first := true
    for s in node.mesh.get_surface_count():
        if surface >= 0 and s != surface:
            continue
        for p: Vector3 in node.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
            var q := node.global_transform*p
            box = AABB(q,Vector3.ZERO) if first else box.expand(q)
            first = false
    return box

func _run() -> void:
    lab = load("res://lab.tscn").instantiate()
    lab._setup_actions()
    root.add_child(lab)
    current_scene = lab
    await ticks(20)
    var rig = lab.trailer_rig
    var art := EightArt.new()
    var stock_offset: Vector3 = rig.hitch_offset()
    for variant in 2:
        lab._set_eight_variant(variant)
        await ticks(60)
        var tag := "variant %d: " % variant
        check(art.has_method("hitch_point"),tag+"EightArt.hitch_point exists")
        if not art.has_method("hitch_point"):
            continue
        var point: Vector3 = art.call("hitch_point",variant)
        check(rig.hitch_offset().is_equal_approx(point),tag+"ball sits at hitch_point")
        check(point.y > 0.2 and point.y < 0.6,tag+"ball at frame height (y=%.3f)" % point.y)
        var bracket: Node3D = rig.tow_bar.get_node_or_null("EightBracket")
        check(bracket != null and bracket.is_visible_in_tree(),tag+"bracket visible")
        if bracket == null:
            continue
        var parts: Array[MeshInstance3D] = []
        for child in bracket.get_children():
            if child is MeshInstance3D and child.mesh is BoxMesh:
                parts.append(child)
        var gap := 99.0
        for part in parts:
            gap = minf(gap,maxf(box_distance(rig.ball(),part)-BALL_RADIUS,0.0))
        check(gap <= 0.03,tag+"ball touches bracket (gap %.3f)" % gap)
        var skin: Node3D = lab.big_body_art[variant]
        var anchor := false
        for part in parts:
            var box := world_aabb(part).grow(0.01)
            for name in ["RearTowHook","SplitRearBumper"]:
                var node := skin.find_child(name,true,false) as MeshInstance3D
                if node != null and box.intersects(world_aabb(node,0)):
                    anchor = true
        check(anchor,tag+"bracket touches the frame hook or the bumper")
        # Real coupling for each trailer, then pull forward.
        var layout = load("res://trailer_layout.gd")
        for kind in rig.trailers.size():
            var trailer: RigidBody3D = rig.trailers[kind]
            var drawbar: Vector3 = rig.tongue(trailer)
            var forward: Vector3 = trailer.global_basis.z
            var position := drawbar+forward*absf(rig.hitch_offset().z)
            position.y = lab.course.sample(position.x,position.z)+0.62
            lab._teleport(position,atan2(-forward.x,-forward.z))
            await ticks(110)
            await press("trailer_hitch")
            check(rig.attached == trailer,tag+"couples trailer %d" % kind)
            if rig.attached != trailer:
                continue
            var start := trailer.global_position
            Input.action_press("Throttle")
            await ticks(550 if kind == 3 else 320)
            Input.action_release("Throttle")
            var error: float = rig.tongue(trailer).distance_to(rig.ball())
            var moved := (trailer.global_position-start).dot(forward)
            print("HITCH variant=",variant," kind=",kind," moved=",moved," error=",error)
            check(moved > 3.0 and error < 0.25,tag+"pulls trailer %d, gap %.3f" % [kind,error])
            Input.action_press("Brakes")
            await ticks(200)
            Input.action_release("Brakes")
            await press("trailer_hitch")
            rig.detach()
    lab._set_eight_variant(-1)
    await ticks(10)
    check(rig.hitch_offset().is_equal_approx(stock_offset),"stock van hitch unchanged")
    var stock_bracket: Node3D = rig.tow_bar.get_node_or_null("EightBracket")
    check(stock_bracket == null or not stock_bracket.visible,"bracket hidden on the stock van")
    print("DONE failures=",failures)
    lab.free()
    quit(1 if failures > 0 else 0)
