extends RefCounted
## Reversing a trailer into one of the marked bays: standing still inside is the result, accuracy gives the
## stars. No scene: the coordinator feeds it numbers and owns texts and records.
const Layout = preload("res://trailer_layout.gd")
const HALF_WIDTHS: Array[float] = [1.06,1.06,1.06,1.21] # by kind of trailer
const DEPTH := Vector2(396.0,405.5) # z of the axle, from and to
const HOLD := 1.0
const STOP_SPEED := 0.3
const CONE_RADIUS := 0.25
const REARM_Z := 388.0 # the axle goes out past this line: a new approach

var _still := 0.0
var _parked := false # this approach has its result
var _cone := false # touched during this approach

## `axle` is x and z; `yaw_error_deg` is the angle between the drawbar and the way out (-Z);
## `cone_gap` is the distance from the axis of the nearest cone to the side of the van or the trailer.
## Returns {} or {"event":"parked","kind":int,"stars":int,"cone":bool}.
func step(dt: float, towing: bool, kind: int, axle: Vector2, yaw_error_deg: float, van_speed: float, cone_gap: float) -> Dictionary:
    if not towing:
        _still = 0.0
        return {}
    if axle.y<REARM_Z:
        _still = 0.0
        _parked = false
        _cone = false
        return {}
    _cone = _cone or cone_gap<CONE_RADIUS
    var offset := _offset(axle.x)
    if _parked or van_speed>=STOP_SPEED or offset>Layout.REVERSE_HALF-HALF_WIDTHS[kind] or axle.y<DEPTH.x or axle.y>DEPTH.y:
        _still = 0.0
        return {}
    _still += dt
    var stars := grade(yaw_error_deg,offset,_cone)
    if _still<HOLD or stars==0:
        return {}
    _parked = true
    return {"event":"parked","kind":kind,"stars":stars,"cone":_cone}

## Only the standing time starts again: the same approach must not give a second result or lose its cone.
func cancel() -> void:
    _still = 0.0

## Stars of a trailer inside a bay, 0 when it stands too crooked.
static func grade(yaw_error_deg: float, offset: float, cone: bool) -> int:
    if yaw_error_deg>12.0:
        return 0
    if yaw_error_deg<=3.0 and offset<=0.3 and not cone:
        return 3
    return 2 if yaw_error_deg<=6.0 and offset<=0.6 else 1

## Distance to the axis of the nearest bay.
static func _offset(x: float) -> float:
    return Layout.REVERSE_BAYS_X.map(func(bay_x: float) -> float: return absf(x-bay_x)).min()
