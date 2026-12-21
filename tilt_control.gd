class_name TiltControl
extends RefCounted
## Optional phone tilt for flight: tilt toward the player climbs, away descends, turning the phone
## like a steering wheel (clockwise) steers right. Neutral is the pose at calibration (take-off).
##
## Sensor convention. `Input.get_gravity()` on Android is the real gravity direction (pointing down)
## in screen axes: x right, y up, z out of the screen toward the player. Godot's
## `GodotInputHandler.onSensorChanged` rotates the raw vector for the display rotation, and
## `InputEventRunnable` (case SENSOR) calls `GodotLib.gravity(-v0,-v1,-v2)`; Android's TYPE_GRAVITY
## points up, so the negation gives down. Upright phone: (0,-g,0); top edge toward the player: the screen
## turns toward the floor, its z axis gets a downward part, so z > 0 (away from the player: z < 0, flat face up is (0,0,-g));
## clockwise as seen by the player: x > 0.
##
## The current gravity is split into a rotation about the screen's x axis (pitch) and then one about
## the screen normal (roll) relative to the calibration vector, so any calibration pose works.
## Limit: past the point where the screen faces straight up the pitch branch is ambiguous (z alone
## cannot tell them apart); there pitch folds back instead of growing, which is harmless for flight.
## Gravity cannot sense rotation about itself: with a phone lying flat, roll reads 0.

const DEAD_ZONE := 4.0
const FULL_TILT := 25.0
## Below this share of gravity in the x-y plane the phone is nearly flat and roll is unreadable.
const FLAT_LIMIT := 0.15

var enabled := false
var gravity_source: Callable = Input.get_gravity
var path := "user://settings.cfg"
var _cal := Vector3(0,-1,0)

func load_setting(from := "user://settings.cfg") -> void:
    path = from
    var cfg := ConfigFile.new()
    enabled = cfg.load(path) == OK and bool(cfg.get_value("flight","tilt",false))

func set_enabled(on: bool) -> void:
    enabled = on
    var cfg := ConfigFile.new()
    cfg.load(path)
    cfg.set_value("flight","tilt",on)
    cfg.save(path)

func calibrate(gravity: Vector3) -> void:
    if gravity.length() >= 1.0:
        _cal = gravity

## x: steering (+ right), y: climb (+ up), both -1..1.
func read(gravity: Vector3) -> Vector2:
    if not enabled or gravity.length() < 1.0 or _cal.length() < 1.0:
        return Vector2.ZERO
    # pitch: rotation about x keeps g.x and the length of (y,z); find the angle that gives the current z
    var rho := Vector2(_cal.y,_cal.z).length()
    var a0 := atan2(_cal.z,-_cal.y)
    var pitch := 0.0
    var after := _cal
    if rho > 1.0:
        var s := clampf(gravity.z/rho,-1.0,1.0)
        var first := wrapf(asin(s)-a0,-PI,PI)
        var second := wrapf(PI-asin(s)-a0,-PI,PI)
        # z alone has two solutions; roll keeps the length of (x,y), so that picks the right one
        var want := Vector2(gravity.x,gravity.y).length()
        var err_first := absf(Vector2(_cal.x,-rho*cos(a0+first)).length()-want)
        var err_second := absf(Vector2(_cal.x,-rho*cos(a0+second)).length()-want)
        if absf(err_first-err_second) < 0.05*gravity.length():
            pitch = first if absf(first) <= absf(second) else second
        else:
            pitch = first if err_first < err_second else second
        after = Vector3(_cal.x,-rho*cos(a0+pitch),rho*sin(a0+pitch))
    var roll := 0.0
    var flat_after := Vector2(after.x,after.y).length()
    if flat_after > FLAT_LIMIT*_cal.length() and Vector2(gravity.x,gravity.y).length() > FLAT_LIMIT*gravity.length():
        roll = wrapf(atan2(gravity.x,-gravity.y)-atan2(after.x,-after.y),-PI,PI)
    return Vector2(_axis(rad_to_deg(roll)),_axis(rad_to_deg(pitch)))

static func _axis(deg: float) -> float:
    var m := absf(deg)
    if m <= DEAD_ZONE:
        return 0.0
    return signf(deg)*clampf((m-DEAD_ZONE)/(FULL_TILT-DEAD_ZONE),0.0,1.0)
