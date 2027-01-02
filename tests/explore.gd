extends SceneTree
var lab: Node3D
var failures := 0
func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)
func ticks(n: int) -> void:
    for i in n:
        await physics_frame
func rock_ray(x: float,z: float,from := 170.0) -> Dictionary:
    var q := PhysicsRayQueryParameters3D.create(Vector3(x,from,z),Vector3(x,-140,z),1)
    return lab.get_world_3d().direct_space_state.intersect_ray(q)
func _initialize() -> void:
    call_deferred("_probe")
func _probe() -> void:
    lab = load("res://lab.tscn").instantiate()
    root.add_child(lab)
    current_scene = lab
    var course: Node = lab.course
    if not course.has_method("exploration_places") or not is_instance_valid(course.get_node_or_null("Destinations")):
        check(false,"new authored locations are wired into the main map")
        quit(1)
        return
    await ticks(65)
    var locations: Array = course.exploration_places()
    check(locations.size()>=5,"five new destinations on the map")
    var points: Dictionary = {}
    for site: Dictionary in locations:
        points[site["id"]] = Vector2(site["x"],site["z"])
        # From the height of a car's roof: the mountain hangar lies under its own portal, and that is no ground.
        var ray := rock_ray(site["x"],site["z"],course.sample(site["x"],site["z"])+5.0)
        check(not ray.is_empty() and absf(ray["position"].y-course.sample(site["x"],site["z"]))<2.1,"ground at "+site["name"])
    var sites := course.get_node("Destinations")
    check(sites.count_category("town") >= 10,"town has individual buildings and streets")
    check(sites.count_category("obstacle") >= 5,"poligon has multiple obstacles")
    check(sites.count_category("rail") >= 7,"station has a platform and rolling stock")
    var deepest := rock_ray(468,65)
    var entry := rock_ray(468,45)
    check(deepest["position"].y < course.ford_water_y() and course.ford_water_y()-deepest["position"].y<0.7,"physical ford has shallow bed")
    check(entry["position"].y > course.ford_water_y(),"ford entrance rises out of the water")
    var before := rock_ray(-418,430)
    var rim := rock_ray(-418,510)
    check(rim["position"].y-before["position"].y>6.0,"quarry has real elevation change")
    var ramp := rock_ray(148,35)
    check(ramp["position"].y-course.sample(148,35)>0.18,"obstacle ramp has real collision")
    lab._teleport(Vector3(468,entry["position"].y+0.63,45),PI)
    await ticks(100)
    check(lab.found_places.has("ford"),"visiting the ford records discovery")
    check(lab.free_mode and lab.run.done==0 and not lab.run.is_finished(),"discovery does not start a race")
    lab.set_mode(2,false)
    var car: Vehicle = lab.car
    var lowest := false
    for i in 2000:
        await physics_frame
        var position := car.global_position
        var forward := -car.global_basis.z
        var intended := Vector3((468.0-position.x)*0.12,0,1.0).normalized()
        var angle := wrapf(atan2(intended.x,intended.z)-atan2(forward.x,forward.z),-PI,PI)
        Input.action_release("Steer Left")
        Input.action_release("Steer Right")
        if absf(angle)>0.07: Input.action_press("Steer Left" if angle>0 else "Steer Right",clampf(absf(angle),0,0.65))
        Input.action_press("Throttle",0.94)
        if absf(position.z-65.0)<3.0 and car.get_wheel_contact_count()>=3:
            lowest = true
        if i%400==0:
            print("FORD trace=",i," p=",position," v=",car.linear_velocity," rpm=",car.motor_rpm," contacts=",car.get_wheel_contact_count())
        if position.z > 86.0:
            break
    Input.action_release("Throttle")
    Input.action_release("Steer Left")
    Input.action_release("Steer Right")
    print("FORD actual finish=",car.global_position," wet_contact=",lowest)
    check(lowest and car.position.z>86.0,"drove the physical ford in 4L with ground contact")
    print("EXPLORE failures=",failures)
    quit(int(failures!=0))
