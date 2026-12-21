extends Node3D
## Low-cost visual soft body. It follows chassis acceleration but applies no force
## to the vehicle; foam and upholstery are represented by damped springs/stops.
const REST := Vector3(0,1.013,1.18)
const STOPS_LOW := Vector3(-.351,-.025,-.30)
const STOPS_HIGH := Vector3(.351,.115,.105)
var shift := Vector3.ZERO
var speed := Vector3.ZERO
var last_point := Vector3.ZERO
var last_velocity := Vector3.ZERO
var filtered_accel := Vector3.ZERO
var pose := Vector3.ZERO
var warmed := false
var previous_yaw := 0.0

func reset_motion() -> void:
    shift = Vector3.ZERO
    speed = Vector3.ZERO
    pose = Vector3.ZERO
    filtered_accel = Vector3.ZERO
    warmed = false
    position = REST
    rotation = Vector3.ZERO
    scale = Vector3.ONE

func move_with_cabin(dt: float, cabin: Transform3D) -> void:
    if dt <= 0.0:
        return
    var sample_point := cabin * REST
    var facing := cabin.basis.z
    var yaw := atan2(facing.x,facing.z)
    if not warmed:
        last_point = sample_point
        last_velocity = Vector3.ZERO
        previous_yaw = yaw
        warmed = true
        return
    var moved := sample_point - last_point
    if moved.length_squared() > 2.25:
        reset_motion()
        return
    var velocity := moved / dt
    var local_accel := cabin.basis.inverse() * ((velocity-last_velocity) / dt)
    filtered_accel = filtered_accel.lerp(local_accel.limit_length(52.0),1.0-exp(-16.0*dt))
    var lean := cabin.basis.inverse() * Vector3.DOWN * 9.81
    var actual_turn := wrapf(yaw-previous_yaw,-PI,PI) / dt
    previous_yaw = yaw
    last_point = sample_point
    last_velocity = velocity
    var force := Vector3(
        -filtered_accel.x * 1.40 + lean.x*.90,
        maxf(-filtered_accel.y-3.0,0.0)*.62 - maxf(filtered_accel.y,0.0)*.17,
        -filtered_accel.z *1.09 + lean.z*.85)
    speed += (force - shift * Vector3(20,41,23) - speed * Vector3(5.1,7.7,5.6))*dt
    shift += speed*dt
    for axis in 3:
        if shift[axis] < STOPS_LOW[axis] or shift[axis] > STOPS_HIGH[axis]:
            shift[axis] = clampf(shift[axis],STOPS_LOW[axis],STOPS_HIGH[axis])
            speed[axis] *= -.26
    var target := Vector3(
        clampf(shift.z*1.6+speed.z*.12,-.28,.21),
        clampf(shift.z*.87-speed.x*.13-actual_turn*.11,-.39,.36),
        clampf(-shift.x*.55+speed.x*.18,-.21,.21))
    pose = pose.lerp(target,1.0-exp(-9.0*dt))
    position = REST+shift
    rotation = pose
    scale.y = 1.0 + clampf(shift.y*1.1 + speed.y*.07,-.09,.055)
