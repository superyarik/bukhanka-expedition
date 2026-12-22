class_name DrivingAssist
extends RefCounted
## How much the game helps the driver of the ordinary 4x4: «Прогулка», «Экспедиция» (default) or
## «Симулятор». The physics is the same for all; only the help differs. The 8x8, flight and the drift
## zone keep their own rules.

const STROLL := 0
const EXPEDITION := 1
const SIMULATOR := 2
const NAMES: Array[String] = ["Прогулка","Экспедиция","Симулятор"]
const NOTES: Array[String] = ["раздатка и блокировки сами, машина держится на подъёме","раздатка вручную, лёгкая помощь","без помощи, старт в 2H"]
## Transfer case at the start of a ride (index in lab.MODE_NAMES).
const START_MODES: Array[int] = [1,1,0]
## Largest share of clutch torque traction control may take; 0 is off.
const SLIP_CUTS: Array[float] = [0.25,0.15,0.0]
const YAW_STRENGTHS: Array[float] = [3.0,1.4,0.35]
## Seconds the brakes stay on by themselves on a slope after the driver lets go of them.
const HOLDS: Array[float] = [INF,1.5,0.0]
const HOLD_SLOPE := 0.03 # sine of the slope along the van
const HOLD_SPEED := 0.35
const LAUNCH_LIMIT := 1.2 # under gas the hold always ends after this long

const STUCK_TIME := 1.2
const STUCK_SPEED := 0.75 # the transfer case shifts down only on a (nearly) standing van
const FREE_SPEED := 5.0
const FREE_SLOPE := 0.10
const FREE_TIME := 2.0
const LOW := 2
const LOCKED := 3

var level := EXPEDITION
var path := "user://settings.cfg"
## Transfer mode to return to when the help is no longer needed; -1: the driver's own choice is on.
var restore_mode := -1
var stuck := 0.0
var free := 0.0
var hold_left := 0.0
var launch := 0.0
var holding := false

func load_setting(from := "user://settings.cfg") -> void:
    path = from
    var cfg := ConfigFile.new()
    level = EXPEDITION
    if cfg.load(path) == OK:
        level = clampi(int(cfg.get_value("driving","assist",EXPEDITION)),STROLL,SIMULATOR)

func set_level(value: int) -> void:
    level = clampi(value,STROLL,SIMULATOR)
    reset()
    var cfg := ConfigFile.new()
    cfg.load(path)
    cfg.set_value("driving","assist",level)
    cfg.save(path)

func reset() -> void:
    restore_mode = -1
    stuck = 0.0
    free = 0.0
    release()

func release() -> void:
    hold_left = 0.0
    launch = 0.0
    holding = false

## The driver moved the transfer lever: keep that choice.
func manual_choice() -> void:
    restore_mode = -1
    stuck = 0.0
    free = 0.0

## Automatic transfer case and diff locks. Returns the mode to engage, or -1 to leave it alone.
## `slope` is the sine of the climb in the direction the driver wants to go.
func pick_mode(dt: float, mode: int, throttle: float, speed: float, slope: float, grounded: bool) -> int:
    if level != STROLL:
        return -1
    if throttle > 0.5 and speed < STUCK_SPEED and grounded:
        free = 0.0
        # Wait until the van really stands: on a slope it can climb 4H is faster than the low range.
        if not holding:
            stuck += dt
        if stuck >= STUCK_TIME and mode < LOCKED:
            stuck = 0.0
            if restore_mode < 0:
                restore_mode = maxi(mode,1)
            return maxi(mode+1,LOW)
        return -1
    if speed >= STUCK_SPEED:
        stuck = 0.0
    if restore_mode >= 0 and speed > FREE_SPEED and absf(slope) < FREE_SLOPE:
        free += dt
        if free >= FREE_TIME:
            var target := restore_mode
            reset()
            return target
    else:
        free = 0.0
    return -1

## Hill hold. `pedals` is (gas, brake) from the driver, `slope` as above, `pull` the share of the
## slope force the wheels already push with. Returns the pedals to use.
func hold(dt: float, pedals: Vector2, speed: float, slope: float, pull: float, grounded: bool) -> Vector2:
    if HOLDS[level] <= 0.0 or not grounded or absf(slope) < HOLD_SLOPE:
        release()
        return pedals
    if pedals.x > 0.01:
        # Downhill there is nothing to hold; uphill wait until the wheels carry the van.
        launch += dt
        if not holding or slope < 0.0 or pull >= 1.0 or launch > LAUNCH_LIMIT:
            holding = false
            hold_left = 0.0
            return pedals
        return Vector2(pedals.x,1.0)
    launch = 0.0
    if speed > HOLD_SPEED and not holding:
        return pedals
    if pedals.y > 0.5:
        hold_left = HOLDS[level]
    elif level == STROLL:
        hold_left = INF
    else:
        hold_left = maxf(0.0,hold_left-dt)
    holding = hold_left > 0.0
    return Vector2(0.0,1.0) if holding else pedals
