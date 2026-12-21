extends SceneTree
var failures := 0
func _initialize() -> void: call_deferred("_probe")
func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    failures += int(not ok)
func ticks(n: int) -> void:
    for i in n: await physics_frame
func place(lab: Node, stop: Dictionary, yaw_offset: float = 0.0) -> void:
    var van: Vehicle = lab.car
    var xy: Vector2 = stop["park"]
    van.global_transform = Transform3D(Basis(Vector3.UP,float(stop["yaw"])+yaw_offset),Vector3(xy.x,lab.course.sample(xy.x,xy.y)+.41,xy.y))
    van.linear_velocity = Vector3.ZERO
    van.angular_velocity = Vector3.ZERO
func _probe() -> void:
    var lab = load("res://lab.tscn").instantiate()
    root.add_child(lab)
    current_scene = lab
    if not lab.get("taxi"):
        check(false,"main scene contains taxi mode")
        quit(1)
        return
    var shift = lab.taxi
    check(shift.stops.size() >= 3 and not shift.enabled,"free roam starts without taxi active")
    check(is_instance_valid(shift.door_art) and shift.door_art.get_parent()==shift.hinge,"separate stamped door GLB attached to the real hinge")
    if is_instance_valid(shift.door_art):
        var mesh: MeshInstance3D = shift.door_art.find_children("*","MeshInstance3D",true,false)[0]
        var area := mesh.get_aabb()
        check(area.size.z>.85 and area.size.y>1.3 and area.size.x<.3,"split door geometry has actual factory-panel dimensions")

    await ticks(8)
    Input.action_press("toggle_taxi")
    await ticks(4)
    Input.action_release("toggle_taxi")
    check(shift.enabled and shift.world.visible,"taxi key enables roadside stops")
    check(shift.waiting.size()==shift.stops.size() and shift.waiting[0].visible,"visible sharks wait at the stops")
    lab.car.freeze = true
    place(lab,shift.stops[0],PI)
    await ticks(16)
    check(shift.state == shift.SEARCHING,"does not send waiting shark through wrong side")
    place(lab,shift.stops[0])
    await ticks(18)
    check(shift.state == shift.BOARDING and shift.hinge.rotation.y > .05,"right door starts visibly opening when parked")
    check(shift.target_index == -1,"no destination until the passenger is aboard")
    Input.action_press("Throttle")
    await ticks(15)
    check(lab.car.throttle_input==0 and lab.car.brake_input>0.95,"drive inputs held while door is open")
    Input.action_release("Throttle")
    await ticks(260)
    check(shift.state == shift.CARRYING and is_zero_approx(shift.hinge.rotation.y),"shark onboard and hinged door shut")
    check(shift.passenger.get_parent()==lab.body_art and shift.passenger.visible,"passenger is visible in the actual cabin")
    check(is_instance_valid(lab.plush) and lab.plush.visible,"original plush remains visible")
    check(shift.target_index >= 0 and shift.target_index!=shift.pickup_index and lab.free_map.taxi_target==shift.target_index and lab.expanded_map.taxi_target==shift.target_index,"dropoff marker reaches both maps")
    place(lab,shift.stops[shift.target_index])
    await ticks(20)
    check(shift.state == shift.ALIGHTING and shift.hinge.rotation.y > .05,"correct destination opens door")
    await ticks(260)
    check(shift.rides==1 and shift.state==shift.SEARCHING and shift.passenger==null and is_zero_approx(shift.hinge.rotation.y),"completed ride resets job and closes door")
    await ticks(35)
    check(shift.state==shift.SEARCHING,"cannot re-board while still parked at completed stop")
    place(lab,shift.stops[2])
    await ticks(20)
    check(shift.state==shift.BOARDING and shift.pickup_index==2,"rail station supports pickup")
    await ticks(260)
    check(shift.state==shift.CARRYING and is_zero_approx(shift.hinge.rotation.y),"rail passenger boards and the door closes")
    lab._new_run()
    await ticks(3)
    check(not shift.enabled and not shift.world.visible,"timed trial removes taxi markers and stops")
    print("TAXI failures=",failures)
    quit(int(failures>0))
