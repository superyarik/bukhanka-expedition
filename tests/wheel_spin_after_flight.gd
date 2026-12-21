extends SceneTree
## Wheels keep rolling forward after flight.stop() rewrites their transform, after an evacuation
## and after a swap between the stock van and the 8x8 shells.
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

## Rotation of every wheel visual about the car's X axis over 20 frames, in car axes (negative is
## forward). Summed frame by frame so a fast wheel does not alias.
func spins() -> Array[float]:
    var car = lab.car
    var n: int = car.wheel_array.size()
    var out: Array[float] = []
    var last: Array[Basis] = []
    for w in car.wheel_array:
        out.append(0.0)
        last.append(car.global_basis.orthonormalized().inverse() * w.wheel_node.global_basis.orthonormalized())
    for f in 20:
        await physics_frame
        for i in n:
            var w = car.wheel_array[i]
            var now: Basis = car.global_basis.orthonormalized().inverse() * w.wheel_node.global_basis.orthonormalized()
            var q := (now * last[i].inverse()).get_rotation_quaternion()
            var ang := q.get_angle()
            if ang > PI:
                ang -= TAU
            out[i] += ang * q.get_axis().x
            last[i] = now
    return out

func drive(label: String) -> void:
    Input.action_press("Throttle")
    await ticks(120)
    var s := await spins()
    Input.action_release("Throttle")
    var bad := 0
    for v in s:
        if not v < -0.3:
            bad += 1
    check(bad == 0 and s.size() > 0, label + " all " + str(s.size()) + " wheels roll forward " + str(s.map(func(v: float) -> String: return "%.2f" % v)))

## Rewrite every wheel visual with a basis turned past 90 degrees about X: Godot then rebuilds the
## ZXY Euler angles as (x, PI, PI). Deterministic stand-in for what flight.stop() does on landing.
func flip_wheels() -> void:
    for w in lab.car.wheel_array:
        var n: Node3D = w.wheel_node
        n.transform = Transform3D(Basis(Vector3.RIGHT, 2.0), n.position)

func _run() -> void:
    lab = load("res://lab.tscn").instantiate()
    lab._setup_actions()
    root.add_child(lab)
    current_scene = lab
    await ticks(20)
    for variant in [-1, 0, 1]:
        lab._set_eight_variant(variant)
        await ticks(60)
        await drive("v%d before flight:" % variant)
        flip_wheels()
        await drive("v%d flipped basis:" % variant)
        # The stock van has beam axles: its per-frame z write hides the flip. Repeat without it.
        var beams := {}
        for w in lab.car.wheel_array:
            beams[w] = w.beam_axle
            w.beam_axle = 0.0
        flip_wheels()
        await drive("v%d flipped basis, no beam axle:" % variant)
        for w in beams:
            w.beam_axle = beams[w]
        for cycle in 3:
            lab.flight.start()
            await ticks(30)
            lab.flight.stop()
            await ticks(60)
            await drive("v%d after flight %d:" % [variant, cycle + 1])
    # Evacuation, swap to an 8x8 and back.
    lab._set_eight_variant(-1)
    await ticks(30)
    lab.flight.start()
    await ticks(20)
    lab.reset_vehicle()
    await ticks(90)
    await drive("evacuated stock van:")
    lab._set_eight_variant(0)
    await ticks(60)
    await drive("swapped to 8x8:")
    lab._set_eight_variant(-1)
    await ticks(60)
    await drive("swapped back:")
    print("FAILURES ", failures)
    quit(1 if failures > 0 else 0)
