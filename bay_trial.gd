extends RefCounted
## Reversing a trailer into one of the marked bays: standing still inside is the result, accuracy gives the
## stars. No scene: the coordinator feeds it numbers and owns texts and records.
const Layout = preload("res://trailer_layout.gd")
## Trailer bodies by kind, from the collision boxes in `trailer_rig.gd` (`_spawn`): half width, then the
## distances from the axle back to the tail and forward to the front of the body.
const HALF_WIDTHS: Array[float] = [1.06,1.06,1.06,1.21]
const TAILS: Array[float] = [1.35,1.76,1.76,2.70]
const FRONTS: Array[float] = [1.15,1.56,1.56,2.20]
const DRAWBAR_HALF := 0.09 # the coupler in `trailer_art.gd`
## Half width and half length: the ordinary van with its bumpers, and the 8x8 with its wheels (the box of
## the parked 8x8 in `mountain_fleet.gd`; the boxes it drives with leave the wheels out).
const VAN_HALF := Vector2(0.99,2.26)
const EIGHT_HALF := Vector2(1.29,2.26)
const DEPTH := Vector2(396.0,405.5) # z of the axle, from and to
const MAX_YAW := 12.0 # degrees
const HOLD := 1.0
const STOP_SPEED := 0.3
const CONE_RADIUS := 0.25
const REARM_Z := 388.0 # the axle goes out past this line: a new approach

## Why a trailer that stands in a bay gets no result.
enum Problem {NONE,SPENT,CROOKED,SIDE,SHALLOW,DEEP}

var _still := 0.0
var _kind := -1 # the trailer of this approach
var _last_z := 0.0 # of the axle, one step ago
var _over := false # this approach has its result or came in through the closed end
var _parked := false # still stands where it got the result
var _cone := false # touched during this approach

## `axle` is x and z; `yaw_error_deg` is the angle between the drawbar and the way out (-Z);
## `cone_gap` is the distance from the axis of the nearest cone to the van or the trailer, 0 inside.
## Returns {} or {"event":"parked","kind":int,"stars":int,"cone":bool}.
func step(dt: float, towing: bool, kind: int, axle: Vector2, yaw_error_deg: float, van_speed: float, cone_gap: float) -> Dictionary:
    if not towing:
        _still = 0.0
        _parked = false
        return {}
    var from_z := _last_z if kind==_kind else axle.y
    _last_z = axle.y
    if axle.y<REARM_Z or kind!=_kind:
        _kind = kind
        _still = 0.0
        _over = false
        _parked = false
        _cone = false
    if axle.y<REARM_Z:
        return {}
    var offset := _offset(axle.x)
    # Only the way into a bay over its back line counts: the yard sends the player north past that line.
    _over = _over or (from_z>Layout.REVERSE_BACK_Z and axle.y<=Layout.REVERSE_BACK_Z and offset<=Layout.REVERSE_HALF)
    _parked = _parked and van_speed<STOP_SPEED
    _cone = _cone or cone_gap<CONE_RADIUS
    if _over or van_speed>=STOP_SPEED or offset>Layout.REVERSE_HALF-HALF_WIDTHS[kind] or axle.y<DEPTH.x or axle.y>DEPTH.y:
        _still = 0.0
        return {}
    var stars := grade(yaw_error_deg,offset,_cone)
    _still = _still+dt if stars>0 else 0.0
    if _still<HOLD:
        return {}
    _over = true
    _parked = true
    return {"event":"parked","kind":kind,"stars":stars,"cone":_cone}

## The first thing that keeps a trailer standing in a bay from a result. Call it after `step`. NONE also while
## it moves, outside the painted bays, and as long as it stands where it got its result.
func problem(kind: int, axle: Vector2, yaw_error_deg: float, van_speed: float) -> Problem:
    var offset := _offset(axle.x)
    if van_speed>=STOP_SPEED or _parked or offset>Layout.REVERSE_HALF or axle.y<Layout.REVERSE_FRONT_Z or axle.y>Layout.REVERSE_BACK_Z:
        return Problem.NONE
    if _over:
        return Problem.SPENT
    if yaw_error_deg>MAX_YAW:
        return Problem.CROOKED
    if offset>Layout.REVERSE_HALF-HALF_WIDTHS[kind]:
        return Problem.SIDE
    if axle.y<DEPTH.x:
        return Problem.SHALLOW
    return Problem.DEEP if axle.y>DEPTH.y else Problem.NONE

## Only the standing time starts again: the same approach must not give a second result or lose its cone.
func cancel() -> void:
    _still = 0.0

## Stars of a trailer inside a bay, 0 when it stands too crooked.
static func grade(yaw_error_deg: float, offset: float, cone: bool) -> int:
    if yaw_error_deg>MAX_YAW:
        return 0
    if yaw_error_deg<=3.0 and offset<=0.3 and not cone:
        return 3
    return 2 if yaw_error_deg<=6.0 and offset<=0.6 else 1

## From `point` to a rectangle around `origin`: `back` and `front` along the unit vector `forward`,
## `half` to each side; 0 inside.
static func box_gap(point: Vector2, origin: Vector2, forward: Vector2, back: float, front: float, half: float) -> float:
    var along := (point-origin).dot(forward)
    var across := absf((point-origin).cross(forward))
    return Vector2(maxf(maxf(-back-along,along-front),0.0),maxf(across-half,0.0)).length()

static func van_gap(point: Vector2, centre: Vector2, forward: Vector2, eight: bool) -> float:
    var size := EIGHT_HALF if eight else VAN_HALF
    return box_gap(point,centre,forward,size.y,size.y,size.x)

## To the body or the drawbar, whichever is nearer; `length` is from the axle to the end of the drawbar.
static func trailer_gap(point: Vector2, kind: int, axle: Vector2, drawbar: Vector2, length: float) -> float:
    return minf(box_gap(point,axle,drawbar,TAILS[kind],FRONTS[kind],HALF_WIDTHS[kind]),
        box_gap(point,axle,drawbar,0.0,length,DRAWBAR_HALF))

## Distance to the axis of the nearest bay.
static func _offset(x: float) -> float:
    var nearest := INF
    for bay_x in Layout.REVERSE_BAYS_X:
        nearest = minf(nearest,absf(x-bay_x))
    return nearest
