extends SceneTree
const L = preload("res://mountain_hangar_layout.gd")
var lab: Node3D
var errors := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool,label: String) -> void:
    print("PASS " if yes else "FAIL ",label)
    errors+=int(not yes)

func ticks(count: int) -> void:
    for i: int in count: await physics_frame

func floor_at(p: Vector3) -> float:
    var ray:=PhysicsRayQueryParameters3D.create(Vector3(p.x,p.y+0.38,p.z),Vector3(p.x,p.y-4.9,p.z),1)
    var hit := lab.get_world_3d().direct_space_state.intersect_ray(ray)
    return hit.position.y if hit.has("position") else NAN

func clearance(p: Vector3,heading: Basis,w : float=2.45,len : float=7.6) -> bool:
    var volume:=BoxShape3D.new()
    volume.size=Vector3(w,3.10,len)
    var test:=PhysicsShapeQueryParameters3D.new()
    test.shape=volume
    test.transform=Transform3D(heading,p+Vector3.UP*1.77)
    test.collision_mask=1
    var excluded: Array[RID]=[lab.car.get_rid()]
    for node: Node in lab.find_children("ParkedEightByEight*","StaticBody3D",true,false):
        excluded.append(node.get_rid())
    test.exclude=excluded
    return lab.get_world_3d().direct_space_state.intersect_shape(test,1).is_empty()

func _probe() -> void:
    lab=load("res://lab.tscn").instantiate()
    root.add_child(lab);current_scene=lab
    await ticks(35)
    check(lab.course.get_node_or_null("MountainHangar")!=null,"expedition instantiates the mountain hangar")
    var points: Array=[L.return_transform(),L.visitor_transform(),L.slot_transform(0),L.slot_transform(1)]
    for i: int in points.size():
        var pose: Transform3D=points[i]
        var floor:=floor_at(pose.origin)
        check(is_finite(floor) and absf(floor-pose.origin.y)<.085, "floor agrees with transform %d: %.3f" % [i,floor])
        check(clearance(pose.origin,pose.basis),"7.6 m van has clearance at transform %d" % i)
    var previous := NAN
    var grade := 0.0
    var support_found := true
    var through := true
    var heading:=L.root_transform().basis
    for x: int in range(430,502):
        var approx := Vector3(x,lab.course.sample(x,L.MOUTH.y),L.MOUTH.y)
        var support := floor_at(approx)
        support_found=support_found and is_finite(support)
        if is_finite(previous) and is_finite(support): grade=maxf(grade,absf(support-previous))
        previous=support
        if x>=460 and x<=499: through=clearance(Vector3(x,support,L.MOUTH.y),heading,2.4,6.2) and through
    check(support_found and grade<.215,"continuous real support along graded branch/vault; max step/grade %.3f" % grade)
    check(through,"unaltered clear driving aisle from the branch through the ramp and vault")
    var arch_q:=PhysicsRayQueryParameters3D.create(L.world_at(Vector3(0,20,-7.2)),L.world_at(Vector3(0,3,-7.2)),1)
    var arch_hit:=lab.get_world_3d().direct_space_state.intersect_ray(arch_q)
    check(arch_hit.has("position") and float(arch_hit["position"].y)>L.FLOOR_TOP+6.6,"real overhead collider above vehicle, not on the portal threshold")
    var near:=Vector3(434.5,lab.course.sample(434.5,L.MOUTH.y),L.MOUTH.y)
    lab._teleport(Vector3(near.x,floor_at(near)+.68,near.z),L.YAW)
    lab.set_mode(2,false)
    await ticks(85)
    var car: Vehicle=lab.car
    for t: int in 6300:
        await physics_frame
        var here := car.global_position
        if t%600==0: print("DRIVE ET ",t," ",here," v=",car.linear_velocity.length()," gear=",car.current_gear)
        if here.x>=485.0: break
        Input.action_release("Steer Left")
        Input.action_release("Steer Right")
        var desire:=Vector3(1,0,(L.MOUTH.y-here.z)*.18)
        var actual:=-car.global_basis.z
        var yawdiff:=wrapf(atan2(desire.x,desire.z)-atan2(actual.x,actual.z),-PI,PI)
        if absf(yawdiff)>.042:
            Input.action_press("Steer Left" if yawdiff>0 else "Steer Right",clampf(absf(yawdiff)*1.24,0,.60))
        Input.action_press("Throttle",clampf(.62+(4.5-car.linear_velocity.length())*.33,.18,1.0))
    Input.action_release("Throttle")
    Input.action_release("Steer Left")
    Input.action_release("Steer Right")
    Input.action_press("Handbrake")
    await ticks(95)
    print("DRIVE final=",car.global_position," contacts=",car.get_wheel_contact_count())
    check(car.global_position.x>=484.7 and absf(car.global_position.z-L.MOUTH.y)<2.4 and car.get_wheel_contact_count()==4,
          "actual stock car drives from branch through the portal and stops on all four wheels")
    quit(int(errors>0))
