class_name TiltControl
extends RefCounted
## Optional phone tilt: turning it steers on the ground and in flight; in flight tilt toward the player climbs, away descends, turning the phone
## like a steering wheel (clockwise) steers right. Neutral is the pose at calibration
## (switching on or the first pedal press; take-off renews the climbing part).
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
## The current z alone gives two pitch angles: one with the top edge still above the bottom edge,
## one with the phone tilted past flat. The one that needs the smaller roll to reach the current
## gravity is the real one; this keeps "away" descending when the phone is held reclined or flat.
## Calibrated nearly flat (on the lap, on a table, lying down), turning about the vertical cannot be
## sensed at all, so there pitch is the plain tilt in the y-z plane and steering is the right edge
## dipping (x > 0), like tilting a tray.
## No valid reading at calibration (sensor still starting or missing): the first valid reading in
## `read()` becomes neutral.

const DEAD_ZONE := 4.0
const FULL_TILT := 25.0
## Below this share of gravity in the x-y plane the phone is nearly flat and roll is unreadable.
const FLAT_LIMIT := 0.15
## Below this share of gravity in the x-y plane both pitch candidates need the same roll.
const BRANCH_LIMIT := 0.02

var enabled := false
var gravity_source: Callable = Input.get_gravity
var path := "user://settings.cfg"
var _cal := Vector3(0,-1,0)
var _calibrated := false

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

## The pose now is neutral. Without a valid reading the next valid one in `read()` is used instead
## of keeping an old pose.
func calibrate(gravity: Vector3) -> void:
    _calibrated = gravity.length() >= 1.0
    if _calibrated:
        _cal = gravity

## Take-off: a new neutral for climbing, but the steering neutral stays, because the driver may be
## in the middle of a turn. A flat or not yet calibrated phone gets a full new neutral.
func calibrate_pitch(gravity: Vector3) -> void:
    var now := Vector2(gravity.x,gravity.y)
    var before := Vector2(_cal.x,_cal.y)
    if not _calibrated or gravity.length() < 1.0 or now.length() < FLAT_LIMIT*gravity.length() or before.length() < FLAT_LIMIT*_cal.length():
        calibrate(gravity)
        return
    var level := before.normalized()*now.length()
    _cal = Vector3(level.x,level.y,gravity.z)

func is_calibrated() -> bool:
    return _calibrated

## x: steering (+ right), y: climb (+ up), both -1..1.
func read(gravity: Vector3) -> Vector2:
    if not enabled or gravity.length() < 1.0:
        return Vector2.ZERO
    if not _calibrated:
        calibrate(gravity)
        return Vector2.ZERO
    if Vector2(_cal.x,_cal.y).length() < FLAT_LIMIT*_cal.length():
        return _read_flat(gravity)
    # pitch: rotation about x keeps g.x and the length of (y,z); find the angle that gives the current z
    var rho := Vector2(_cal.y,_cal.z).length()
    var a0 := atan2(_cal.z,-_cal.y)
    var pitch := 0.0
    var after := _cal
    if rho > 1.0:
        var s := clampf(gravity.z/rho,-1.0,1.0)
        var first := wrapf(asin(s)-a0,-PI,PI)
        var second := wrapf(PI-asin(s)-a0,-PI,PI)
        # Both give the same z and the same length of (x,y); they differ in which side of the x axis
        # the (x,y) part ends up. Take the one the smaller roll turns into the current gravity.
        var now := Vector2(gravity.x,gravity.y)
        if now.length() < BRANCH_LIMIT*gravity.length():
            pitch = first if absf(first) <= absf(second) else second
        else:
            var turn_first := absf(Vector2(_cal.x,-rho*cos(a0+first)).angle_to(now))
            var turn_second := absf(Vector2(_cal.x,-rho*cos(a0+second)).angle_to(now))
            pitch = first if turn_first <= turn_second else second
        after = Vector3(_cal.x,-rho*cos(a0+pitch),rho*sin(a0+pitch))
    var roll := 0.0
    var flat_after := Vector2(after.x,after.y).length()
    if flat_after > FLAT_LIMIT*_cal.length() and Vector2(gravity.x,gravity.y).length() > FLAT_LIMIT*gravity.length():
        roll = wrapf(atan2(gravity.x,-gravity.y)-atan2(after.x,-after.y),-PI,PI)
    return Vector2(_axis(rad_to_deg(roll)),_axis(rad_to_deg(pitch)))

## Calibrated nearly flat: pitch is the change of the tilt in the y-z plane, steering the change of
## the right edge's dip.
func _read_flat(gravity: Vector3) -> Vector2:
    var pitch := wrapf(atan2(gravity.z,-gravity.y)-atan2(_cal.z,-_cal.y),-PI,PI)
    var roll := asin(clampf(gravity.x/gravity.length(),-1.0,1.0))-asin(clampf(_cal.x/_cal.length(),-1.0,1.0))
    return Vector2(_axis(rad_to_deg(roll)),_axis(rad_to_deg(pitch)))

static func _axis(deg: float) -> float:
    var m := absf(deg)
    if m <= DEAD_ZONE:
        return 0.0
    return signf(deg)*clampf((m-DEAD_ZONE)/(FULL_TILT-DEAD_ZONE),0.0,1.0)
