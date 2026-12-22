extends SceneTree
var lab: Node3D
var failures := 0
var swap_frames := 0
var overlap_frames := 0

func _watch_swap() -> void:
    if not lab.flight.active:
        return
    swap_frames += 1
    var engines: bool = lab.flight.engine_pods.any(func(n: Node3D) -> bool: return n.is_visible_in_tree())
    var tires: bool = lab.car.wheel_array.any(func(w: Wheel) -> bool: return w.wheel_node.visible)
    overlap_frames += int(engines and tires)

func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)
func ticks(n: int) -> void:
    for i in n:
        await physics_frame
func push(action: String) -> void:
    Input.action_press(action)
    await ticks(2)
    Input.action_release(action)
    await ticks(3)
func all_wheels(visible: bool) -> bool:
    for wheel: Wheel in lab.car.wheel_array:
        if wheel.wheel_node.visible != visible:
            return false
    return true
func _initialize() -> void:
    call_deferred("_probe")
func _probe() -> void:
    lab = load("res://lab.tscn").instantiate()
    root.add_child(lab)
    current_scene = lab
    if not is_instance_valid(lab.get("grass_tracks")) or not lab.flight.has_method("_update_landing_gear"):
        check(false,"tracked grass and retractable wheels are integrated")
        quit(1)
        return
    await ticks(120)
    check(all_wheels(true),"all four wheels visible on ground")
    Input.action_press("Throttle")
    await ticks(240)
    Input.action_release("Throttle")
    check(lab.grass_tracks.segment_count==0,"asphalt approach has no grass tracks")
    var z := 13.0
    var centre: Vector3 = lab.course.point_at(z)
    var x := centre.x-10.0
    lab._teleport(Vector3(x,lab.course.sample(x,z)+0.64,z),PI)
    await ticks(115)
    check(lab.course.grass_coverage(x,z)>0.7,"off-road test begins on visually grassy terrain")
    Input.action_press("Throttle")
    await ticks(470)
    Input.action_release("Throttle")
    await ticks(30)
    var marked: int = lab.grass_tracks.segment_count
    check(marked>=5 and lab.grass_tracks.mesh_triangles()>0,"moving tires create visible ribbon mesh on actual meadow")
    lab._teleport(centre+Vector3.UP*0.64,PI)
    await ticks(115)
    check(lab.grass_tracks.segment_count==marked,"grass tracks hang around after leaving area or respawn")
    physics_frame.connect(_watch_swap)
    await push("toggle_flight")
    await ticks(65)
    check(lab.flight.gear_tuck>0.0 and lab.flight.gear_tuck<1.0,"gear retracts by animation")
    await ticks(195)
    check(lab.flight.active and all_wheels(false),"all tire meshes are hidden once retracted")
    check(lab.flight.engine_pods.all(func(n: Node3D) -> bool: return n.visible and n.scale.is_equal_approx(Vector3.ONE)),"engines are fully out once the wheels are gone")
    var body_art: Node3D = lab.car.get_node("ArtBody")
    Input.action_press("Throttle")
    Input.action_press("Steer Left")
    await ticks(65)
    Input.action_release("Throttle")
    Input.action_release("Steer Left")
    check(absf(body_art.rotation.z)>0.035 and absf(lab.car.rotation.z)<0.001,"body banks under steering, physics box remains level")
    check(lab.grass_tracks.segment_count==marked,"no new marks during flight")
    await push("toggle_flight")
    var extended_in_air := false
    for i in 840:
        await physics_frame
        if lab.flight.active and all_wheels(true) and lab.flight.gear_tuck<0.24:
            extended_in_air = true
        if not lab.flight.active:
            break
    physics_frame.disconnect(_watch_swap)
    check(swap_frames>300 and overlap_frames==0,"wheels and engines are never visible together (%d of %d frames)" % [overlap_frames,swap_frames])
    await ticks(150)
    check(extended_in_air,"wheels visibly extend before touchdown")
    check(not lab.flight.active and all_wheels(true) and lab.car.get_wheel_contact_count()>=3,"parking and tire physics return after landing")
    print("CYBER_TRACKS failures=",failures)
    quit(int(failures!=0))
