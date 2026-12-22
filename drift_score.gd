extends RefCounted
## Points for one slide on the drift pad. No scene: the coordinator feeds it numbers and owns texts and records.
const MIN_ANGLE := 15.0 # degrees between the nose and the way the van moves
const MAX_ANGLE := 75.0
const MIN_SPEED := 5.0
const GRACE := 0.6 # s without points before the slide is over
const MAX_SLIDE := 8.0 # s of points in one slide
const RATE := 10.0
const MIN_BANK := 50.0 # a weaker slide ends without a result
## Measured 2026-12-22 in tests/site_trials.gd, full gas and one steering key for 9 s: S_easy = 858 (entry at
## 8 m/s), S_fast = 991 (14 m/s). Three stars: 0.9 of the larger; two and one: 0.6 and 0.25 of that; steps of 50.
const STARS: Array[float] = [200.0,500.0,850.0]

var current := 0.0
var sliding := false
var _scored := 0.0 # s that gave points
var _gap := 0.0 # s since the last points

## Returns the points of a slide that has just ended, or 0.
func step(dt: float, speed: float, angle_deg: float, on_pad: bool) -> float:
    if on_pad and speed>=MIN_SPEED and angle_deg>=MIN_ANGLE and angle_deg<=MAX_ANGLE:
        sliding = true
        _gap = 0.0
        var part := minf(dt,MAX_SLIDE-_scored)
        _scored += part
        current += RATE*speed*angle_deg/30.0*part
        return 0.0
    if not sliding:
        return 0.0
    _gap += dt
    if _gap<=GRACE:
        return 0.0
    var points := current
    cancel()
    return points if points>=MIN_BANK else 0.0

func cancel() -> void:
    current = 0.0
    sliding = false
    _scored = 0.0
    _gap = 0.0

## The slide goes on, but gives no more points.
func full() -> bool:
    return _scored>=MAX_SLIDE

static func stars(best: float) -> int:
    return STARS.filter(func(threshold: float) -> bool: return best>=threshold).size()
