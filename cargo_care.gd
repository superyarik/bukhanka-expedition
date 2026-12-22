extends RefCounted
## Integrity of a cargo, 100 % downwards: sharp jolts and lying on the side take it away. No scene: the
## owner feeds it the velocity and the up vector of the body that carries the cargo.
## A0 and GAIN are calibrated with tests/cargo_bench.gd, 2026-12-22. Losses at 1.5 and 8.0: boat, full
## throttle on the smooth road and a stop 0.0; boat, full throttle over the diagonal bumps 34.4; flatbed 8×8
## on the smooth road 0.0; flatbed 8×8 over the bumps at 20 km/h 10.3; 30 s of standing 0.0.
## The line over the bumps matters: tiny changes of steering give 21…52 with the boat and 9.5…15.6 on the 8×8.
## 0.3 s of free fall (0.44 m) cost 96.5 before the landing, 1 s of firm braking at 7.5 m/s² costs 0.
const A0 := 1.5 # m/s², a weaker vertical jolt is free
const GAIN := 8.0
const A0_FLAT := 10.0 # m/s², the same along the ground: above firm braking with a trailer, 7.5
const GAIN_FLAT := 0.5
const TAU := 0.08 # s, smoothing of the acceleration
const TELEPORT_DV := 15.0 # m/s in one frame: not a jolt
const TIPPED_UP := 0.5 # `up.y` below this is lying on the side
const TIPPED_RATE := 25.0 # % per second
const RESCUE := 15.0 # price of a recovery

var integrity := 100.0
var _velocity := Vector3.ZERO
var _accel := Vector3.ZERO # smoothed
var _skip := true

func reset() -> void:
    integrity = 100.0
    skip()

## The next frame does not count: call it after a teleport, a coupling or a landing.
func skip() -> void:
    _skip = true

func step(dt: float, velocity: Vector3, up: Vector3) -> void:
    if dt<=0.0:
        return
    var change := velocity-_velocity
    _velocity = velocity
    if _skip or change.length()>TELEPORT_DV:
        _skip = false
        _accel = Vector3.ZERO
        return
    _accel = _accel.lerp(change/dt,1.0-exp(-dt/TAU))
    var flat := Vector2(_accel.x,_accel.z).length()
    var loss := GAIN*pow(maxf(0.0,absf(_accel.y)-A0),2.0)*dt+GAIN_FLAT*pow(maxf(0.0,flat-A0_FLAT),2.0)*dt
    if up.y<TIPPED_UP:
        loss += TIPPED_RATE*dt
    penalize(loss)

func penalize(points: float) -> void:
    integrity = clampf(integrity-points,0.0,100.0)

## 1 for any delivery, 2 from 70 %, 3 from 90 %; a delivery that flew gets no more than 1.
static func stars(value: float, flew: bool) -> int:
    if flew or value<70.0:
        return 1
    return 3 if value>=90.0 else 2
