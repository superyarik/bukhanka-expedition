extends RefCounted
## One attempt at the clay climb: from a standing start at the bottom of the ruts to the top, a stop or
## the edge of the ruts. No scene: the coordinator feeds it numbers and owns texts and records.
const ClayClimb = preload("res://clay_climb.gd")
const START := Rect2(ClayClimb.X-3.0,531.0,6.0,7.0) # x and z
const BASE_Z := 538.0
const TOP_Z := 570.0
const LENGTH := 32.0
const LANE_HALF := 1.4
const ARM_SPEED := 0.5
const GO_SPEED := 0.8
const STALL_SPEED := 0.4
const STALL_TIME := 2.0
const EXIT_Z := 529.0
const MIN_METRES := 1.0 # a shorter attempt ends without a result
const UPHILL := 0.7 # smallest `heading_z` of a van that faces the climb

enum State {IDLE,ARMED,CLIMBING}
var _state := State.IDLE
var _mode := 0 # the strongest transfer mode of the attempt
var _farthest := 0.0 # metres above BASE_Z; rolling back does not take them away
var _still := 0.0

## `heading_z` is the z of the unit vector forward. Returns {}, {"event":"armed"} or
## {"event":"done","mode":int,"metres":float,"top":bool}.
func step(dt: float, pos: Vector3, speed: float, heading_z: float, mode: int) -> Dictionary:
    match _state:
        State.IDLE:
            if _at_start(pos) and not _out_of_ruts(pos) and speed<ARM_SPEED and heading_z>UPHILL:
                _state = State.ARMED
                return {"event":"armed"}
        State.ARMED:
            if speed>GO_SPEED or pos.z>BASE_Z: # a slow crawl up the hill counts too
                _state = State.CLIMBING
                _mode = mode
                _farthest = 0.0
                _still = 0.0
            elif not _at_start(pos) and _out_of_ruts(pos): # crept away
                _state = State.IDLE
        State.CLIMBING:
            return _climb(dt,pos,speed,mode)
    return {}

## The van stands at the start and may go.
func armed() -> bool:
    return _state==State.ARMED

func cancel() -> void:
    _state = State.IDLE

## 1 for any attempt, 2 for the top, 3 for the top and an attempt in each mode.
static func stars(metres_by_mode: Array) -> int:
    var tried := metres_by_mode.filter(func(metres: float) -> bool: return metres>0.0).size()
    if tried==0:
        return 0
    if metres_by_mode.max()<LENGTH:
        return 1
    return 3 if tried==metres_by_mode.size() else 2

func _climb(dt: float, pos: Vector3, speed: float, mode: int) -> Dictionary:
    _mode = maxi(_mode,mode)
    _farthest = clampf(pos.z-BASE_Z,_farthest,LENGTH)
    _still = _still+dt if speed<STALL_SPEED else 0.0
    var top := pos.z>=TOP_Z
    if not top and _still<=STALL_TIME and not _out_of_ruts(pos):
        return {}
    _state = State.IDLE
    if _farthest<MIN_METRES:
        return {}
    return {"event":"done","mode":_mode,"metres":_farthest,"top":top}

func _at_start(pos: Vector3) -> bool:
    return START.has_point(Vector2(pos.x,pos.z))

func _out_of_ruts(pos: Vector3) -> bool:
    return absf(pos.x-ClayClimb.X)>LANE_HALF or pos.z<EXIT_Z
