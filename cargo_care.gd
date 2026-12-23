extends RefCounted
## Integrity of a cargo, 100 % downwards: sharp jolts and lying on the side take it away. No scene: the
## owner feeds it the velocity and the up vector of the body that carries the cargo.
## The loss is linear in the acceleration above a threshold, so a gain is % per m/s of speed change above it.
## A0 and GAIN were calibrated on the real routes, 2026-12-23. At 2.0 and 10.5 a driver who slows down for the
## rough spots and picks his line arrives with 91…97 % of the kart and at least 98 % of the other trailers; one who
## aims at 12 m/s arrives with 52 % of the motorcycle and 65 % of the boat.
## tests/cargo_bench.gd only guards against regressions. Over 21 tiny changes of steering its bumps took 11.1…22.7
## with the boat and 4.9…8.3 on the flatbed 8×8; the smooth road and standing took nothing.
## 0.3 s of free fall (0.44 m) and the landing cost 35.0, 2 s of firm braking at 7.5 m/s² cost 0.
const A0 := 2.0 # m/s², a weaker vertical jolt is free
const GAIN := 10.5
const A0_FLAT := 10.0 # m/s², the same along the ground: above firm braking with a trailer, 7.5
const GAIN_FLAT := 6.0 # a stop from 10 m/s against an obstacle takes about half
const TAU := 0.08 # s, smoothing of the acceleration
const TELEPORT_DV := 40.0 # m/s in one frame: no crash does that, so it is not a jolt; the owner announces teleports
const SETTLE := 1.5 # s, for `skip` after a teleport, a coupling or a landing: the drop and the suspension
const TIPPED_UP := 0.5 # `up.y` below this is lying on the side
const TIPPED_RATE := 25.0 # % per second
const RESCUE := 15.0 # price of a recovery

# The sensitivity, by default that of a cargo; the bus sets its own.
var a0 := A0
var gain := GAIN
var a0_flat := A0_FLAT
var gain_flat := GAIN_FLAT
var integrity := 100.0
var _velocity := Vector3.ZERO
var _accel := Vector3.ZERO # smoothed
var _skip := true # the next frame
var _skip_left := 0.0 # s

## Whole cargo again; a longer skip that is already running goes on.
func reset() -> void:
    integrity = 100.0
    skip()

## Nothing counts for `seconds`, and never the next frame. A later call can only make the time longer.
func skip(seconds := 0.0) -> void:
    _skip = true
    _skip_left = maxf(_skip_left,seconds)

func step(dt: float, velocity: Vector3, up: Vector3) -> void:
    if dt<=0.0:
        return
    var change := velocity-_velocity
    _velocity = velocity
    var skipped := _skip or _skip_left>0.0
    _skip = false
    _skip_left = maxf(0.0,_skip_left-dt)
    if skipped or change.length()>TELEPORT_DV:
        _accel = Vector3.ZERO
        return
    _accel = _accel.lerp(change/dt,1.0-exp(-dt/TAU))
    var flat := Vector2(_accel.x,_accel.z).length()
    var loss := (gain*maxf(0.0,absf(_accel.y)-a0)+gain_flat*maxf(0.0,flat-a0_flat))*dt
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
