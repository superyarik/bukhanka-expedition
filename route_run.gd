extends RefCounted

enum State { READY, RUNNING, FINISHED }
const RESCUE_PENALTY := 5.0
const GATE_HALF_WIDTH := 3.25

var gates: PackedVector3Array
var splits := PackedFloat32Array()
var state: State = State.READY
var elapsed := 0.0
var done := 0
var rescues := 0

func configure(points: PackedVector3Array) -> void:
    gates = points
    reset()

func reset() -> void:
    done = 0
    elapsed = 0.0
    rescues = 0
    splits.clear()
    state = State.READY

func start_at(_start: Vector3) -> void:
    if state == State.READY:
        state = State.RUNNING

func is_finished() -> bool:
    return state == State.FINISHED

func total() -> float:
    return elapsed + rescues * RESCUE_PENALTY

func recover() -> void:
    if state == State.RUNNING:
        rescues += 1

func advance(dt: float, earlier: Vector3, later: Vector3) -> int:
    if state != State.RUNNING:
        return 0
    var initial_done := done
    var frame_start := elapsed
    elapsed += dt
    if later.z <= earlier.z:
        return 0
    while done < gates.size():
        var gate := gates[done]
        if earlier.z > gate.z or later.z < gate.z:
            break
        var f := (gate.z - earlier.z) / (later.z - earlier.z)
        var crossing := earlier.lerp(later, f)
        if absf(crossing.x - gate.x) > GATE_HALF_WIDTH or absf(crossing.y - gate.y - 0.5) > 2.8:
            break
        var split := frame_start + dt * f
        splits.append(split + rescues * RESCUE_PENALTY)
        done += 1
        if done == gates.size():
            elapsed = split
            state = State.FINISHED
            break
    return done - initial_done
