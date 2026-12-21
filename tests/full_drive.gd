extends SceneTree
# Automated driver solely for route verification, not available in the game.
func _initialize() -> void:
    call_deferred("_probe")

func _probe() -> void:
    var lab = load("res://lab.tscn").instantiate()
    root.add_child(lab)
    current_scene = lab
    lab._new_run()
    for i in 200:
        await physics_frame
    var ride = lab.car
    lab.set_mode(2)
    var furthest := 0.0
    var checkpoints := 0
    var start: Vector3 = ride.position
    for i in (335*120):
        await physics_frame
        var pos: Vector3 = ride.position
        var ahead := clampf(pos.z+6.6,0.0,lab.STAGES[-1]["check_z"]+5.0)
        var guide: Vector3 = lab.course.point_at(ahead)
        var yaw_dir: Vector3 = -ride.global_basis.z
        var desired := (guide-pos)
        var drive_angle := atan2(desired.x,desired.z)
        var yaw_delta := wrapf(drive_angle-atan2(yaw_dir.x,yaw_dir.z),-PI,PI)
        var curvature := atan(4.6*sin(yaw_delta)/maxf(0.1,Vector2(desired.x,desired.z).length()))/0.698
        var steering := signf(curvature)*pow(clampf(absf(curvature),0,0.57),1.0/1.5)
        Input.action_release("Steer Left")
        Input.action_release("Steer Right")
        if absf(steering) > 0.01:
            Input.action_press("Steer Left" if steering>0 else "Steer Right",absf(steering))
        var speed: float = ride.linear_velocity.length()
        var demand := clampf((4.0 - speed) * 0.45 + 0.36,0.12,1.0)
        Input.action_press("Throttle",demand)
        if speed > 4.5:
            Input.action_press("Brakes",0.30)
        else:
            Input.action_release("Brakes")
        furthest=maxf(pos.z,furthest)
        if lab.run.done != checkpoints:
            checkpoints = lab.run.done
            print("DRIVE gate=",checkpoints," t=",i/120.0," pos=",pos," speed_kmh=",ride.linear_velocity.length()*3.6)
        if i%2400 == 0:
            print("TRACE t=",i/120.0," pos=",pos," best_z=",furthest," yaw=",yaw_dir," mode=",lab.mode," grip=",ride.get_wheel_contact_count()," z0=",start.z)
        if lab.run.is_finished():
            print("DRIVE finish=",lab.run.total()," rescues=",lab.run.rescues)
            quit(0)
            return
        if not pos.is_finite() or (i>8400 and furthest<32.0):
            break
    print("DRIVE unfinished gates=",checkpoints," furthest=",furthest)
    quit(1)
