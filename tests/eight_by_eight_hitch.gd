extends SceneTree
## Both 8x8 shells carry the tow ball at frame height on a visible bracket, and every trailer
## still couples to them with the real hitch key and stays coupled while pulled forward.
## Coupling takes the height gap up by pitching the trailer about its rear axle: no jump of the
## whole trailer in the coupling frame and no fall afterwards.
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

## Press P and watch the trailer: rise of its origin in the coupling frame, then the fastest
## downward speed of the origin, the drop and the final nose-up pitch over the next second.
func couple_and_watch(trailer: RigidBody3D) -> Dictionary:
    var rig = lab.trailer_rig
    var before := trailer.global_position.y
    var cargo := trailer.get_node_or_null("SportsCar") as Node3D
    var cargo_local := trailer.global_transform.affine_inverse()*cargo.global_transform if cargo != null else Transform3D()
    Input.action_press("trailer_hitch")
    var frames := 0
    while rig.attached != trailer and frames < 6:
        await physics_frame
        frames += 1
    Input.action_release("trailer_hitch")
    var out := {"coupled": rig.attached == trailer}
    if not out.coupled:
        return out
    out.rise = trailer.global_position.y-before
    out.cargo_follows = cargo == null or (trailer.global_transform.affine_inverse()*cargo.global_transform).is_equal_approx(cargo_local)
    var dt := 1.0/float(Engine.physics_ticks_per_second)
    var last := trailer.global_position.y
    var top := last
    var low := last
    var fall_speed := 0.0
    for i in Engine.physics_ticks_per_second:
        await physics_frame
        var y := trailer.global_position.y
        fall_speed = maxf(fall_speed,(last-y)/dt)
        top = maxf(top,y)
        low = minf(low,y)
        last = y
    out.fall_speed = fall_speed
    out.drop = top-low
    out.pitch = rad_to_deg(asin(clampf(trailer.global_basis.z.normalized().y,-1.0,1.0)))
    return out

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
    # Each 8x8 meets every trailer parked as it was spawned: level on its wheels and leg.
    var rest := {}
    for trailer: RigidBody3D in rig.trailers:
        rest[trailer] = trailer.global_transform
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
            trailer.global_transform = rest[trailer]
            var drawbar: Vector3 = rig.tongue(trailer)
            var forward: Vector3 = trailer.global_basis.z
            var position := drawbar+forward*absf(rig.hitch_offset().z)
            position.y = lab.course.sample(position.x,position.z)+0.62
            lab._teleport(position,atan2(-forward.x,-forward.z))
            await ticks(110)
            var gap_y: float = (rig.tongue(trailer)-rig.ball()).y
            var watch := await couple_and_watch(trailer)
            check(watch.coupled,tag+"couples trailer %d" % kind)
            if not watch.coupled:
                continue
            print("COUPLE variant=",variant," kind=",kind," gap_y=%.3f rise=%.3f drop=%.3f fall_speed=%.2f pitch=%.1f" % [gap_y,watch.rise,watch.drop,watch.fall_speed,watch.pitch])
            check(watch.rise < 0.15,tag+"trailer %d does not jump up when coupling (origin rise %.3f m)" % [kind,watch.rise])
            check(watch.fall_speed < 1.0,tag+"trailer %d does not slam down after coupling (max fall %.2f m/s)" % [kind,watch.fall_speed])
            check(watch.cargo_follows,tag+"trailer %d cargo moves with the trailer" % kind)
            await ticks(2)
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
            check(rig.attached == null,tag+"P drops trailer %d" % kind)
            rig.detach()
            var bar: Vector3 = rig.tongue(trailer)
            var parked: float = bar.y-lab.course.sample(bar.x,bar.z)
            check(absf(parked-rig.PARK_HEIGHT) < 0.06,tag+"dropped trailer %d rests on its leg, drawbar %.3f m up" % [kind,parked])
    lab._set_eight_variant(-1)
    await ticks(10)
    check(rig.hitch_offset().is_equal_approx(stock_offset),"stock van hitch unchanged")
    # A trailer dropped by an 8x8 is back in the stock van's reach.
    var last: RigidBody3D = rig.trailers[3]
    var ahead: Vector3 = Vector3(last.global_basis.z.x,0,last.global_basis.z.z).normalized()
    var spot: Vector3 = rig.tongue(last)+ahead*absf(rig.hitch_offset().z)
    spot.y = lab.course.sample(spot.x,spot.z)+0.62
    lab._teleport(spot,atan2(-ahead.x,-ahead.z))
    await ticks(110)
    await press("trailer_hitch")
    check(rig.attached == last,"stock van couples a trailer the 8x8 dropped")
    rig.detach()
    var stock_bracket: Node3D = rig.tow_bar.get_node_or_null("EightBracket")
    check(stock_bracket == null or not stock_bracket.visible,"bracket hidden on the stock van")
    print("DONE failures=",failures)
    lab.free()
    quit(1 if failures > 0 else 0)
