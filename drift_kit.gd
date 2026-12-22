extends Node
## Snapshot installed hardware once. Blend from that snapshot, not from already modified values.
const Site = preload("res://drift_layout.gd")
const SHOWN_STEER := deg_to_rad(52.0)
var blend := 0.0
var active := false
var car: Vehicle
var wing: Node3D
var splitter: Node3D
var skirts: Array[Node3D] = []
var baseline := {}
var wheels: Array[Dictionary] = []
var stock_final := 1.0
var low_range := 1.0
var progress := 0.0
var part_metal := StandardMaterial3D.new()
var part_dark := StandardMaterial3D.new()
var part_color := StandardMaterial3D.new()

func setup(vehicle: Vehicle, body: Node3D, final_ratio: float, reduction: float) -> void:
    car = vehicle
    stock_final = final_ratio
    low_range = reduction
    for property: String in ["max_torque","max_rpm","max_clutch_torque","max_steering_angle","steering_slip_assist","countersteer_assist","stability_yaw_strength","throttle_speed"]:
        baseline[property] = float(car.get(property))
    for w: Wheel in car.wheel_array:
        var snapshot := {"wheel":w,"pos":w.position,"scale":w.wheel_node.scale,"ack":w.ackermann}
        for property: String in ["tire_width","spring_length","spring_rate","antiroll","slow_bump","slow_rebound","fast_bump","fast_rebound"]:
            snapshot[property] = float(w.get(property))
        wheels.append(snapshot)
    _build(body if body != null else car)
    _dress(0.0)

func _build(parent: Node3D) -> void:
    part_metal.albedo_color = Color("#4c555b")
    part_metal.metallic = 0.72
    part_metal.roughness = 0.38
    part_dark.albedo_color = Color("#171e27")
    part_dark.metallic = 0.28
    part_dark.roughness = 0.33
    part_color.albedo_color = Color("#68c3bb")
    part_color.metallic = 0.34
    part_color.roughness = 0.40
    wing = Node3D.new()
    wing.name = "DeployableRearWing"
    parent.add_child(wing)
    var flap := _part(wing,Vector3(0,0.34,0.17),Vector3(1.95,0.082,0.43),part_dark)
    flap.rotation.x = deg_to_rad(-12.0)
    _part(flap,Vector3(0,0.028,-0.196),Vector3(1.98,0.019,0.022),part_color)
    for side in [-1,1]:
        var strut := _part(wing,Vector3(side*0.61,0.16,0.01),Vector3(0.064,0.44,0.10),part_metal)
        strut.rotation.x = deg_to_rad(15.0)
        _part(flap,Vector3(side*0.98,0.022,0.0),Vector3(0.035,0.17,0.49),part_dark)
        var skirt := Node3D.new()
        parent.add_child(skirt)
        skirts.append(skirt)
        _part(skirt,Vector3(0,0,0),Vector3(0.16,0.083,1.41),part_dark)
        _part(skirt,Vector3(side*0.079,0.019,0),Vector3(0.016,0.031,1.30),part_color)
    splitter = Node3D.new()
    splitter.name = "DeployableFrontSplitter"
    parent.add_child(splitter)
    _part(splitter,Vector3.ZERO,Vector3(1.79,0.065,0.43),part_dark)
    _part(splitter,Vector3(0,0.022,-0.204),Vector3(1.72,0.018,0.033),part_color)
    for side in [-1,1]:
        _part(splitter,Vector3(side*0.88,0.065,0),Vector3(0.039,0.14,0.34),part_dark)

func _part(parent: Node3D,p: Vector3,size: Vector3,mat: StandardMaterial3D) -> MeshInstance3D:
    var mesh := BoxMesh.new()
    mesh.size = size
    mesh.material = mat
    var piece := MeshInstance3D.new()
    piece.mesh = mesh
    parent.add_child(piece)
    piece.position = p
    return piece

func _dress(t: float) -> void:
    var show := t > 0.015
    wing.visible = show
    wing.position = Vector3(0,lerpf(1.16,1.65,t),lerpf(1.48,1.97,t))
    wing.rotation.x = lerpf(-1.28,-0.10,t)
    wing.scale = Vector3(1,lerpf(0.28,1.0,t),lerpf(0.55,1.0,t))
    splitter.visible = show
    splitter.position = Vector3(0,lerpf(0.41,0.213,t),lerpf(-1.65,-2.16,t))
    splitter.rotation.x = lerpf(-0.88,0.0,t)
    for i in skirts.size():
        var side := -1.0 if i==0 else 1.0
        skirts[i].visible = show
        skirts[i].position = Vector3(side*lerpf(0.80,0.989,t),lerpf(0.36,0.233,t),-0.01)
        skirts[i].rotation.z = side*lerpf(1.3,0.0,t)

## In a slide the countersteer assist takes nearly all of the steering back, so the real front
## wheels stand almost straight. Draw them turned the way the driver steers, at least SHOWN_STEER
## per unit of steering; the physics keeps its own angle.
func _shown_steer(w: Wheel) -> float:
    var amount := car.steering_amount
    var side := signf(amount)
    var lacking := maxf(0.0,absf(amount)*SHOWN_STEER-side*w.rotation.y)
    return side*lacking*smoothstep(0.0,0.2,absf(amount))*blend

func sync_visual_wheels() -> void:
    for snap in wheels:
        var w: Wheel = snap["wheel"]
        var saved: Vector3 = snap["scale"]
        var home: Vector3 = snap["pos"]
        w.visual_steer = _shown_steer(w) if home.z<0.0 else 0.0
        w.wheel_node.scale = saved*Vector3(lerpf(1.0,1.34 if home.z<0.0 else 1.53,blend),1.0,1.0)

func advance(dt: float, eligible: bool, selected_mode: int, wheels_retracted: bool) -> bool:
    var position := car.global_position
    var p := Vector2(position.x,position.z)
    var was_active := active
    active = eligible and absf(position.y-Site.ELEVATION)<4.0 and Site.enabled_at(p,active)
    var old := blend
    progress = move_toward(progress,1.0 if active else 0.0,dt*(1.15 if active else 1.35))
    blend = smoothstep(0.0,1.0,progress)
    if blend==0.0 and old==0.0:
        return active!=was_active
    var t := blend
    car.max_torque = lerpf(baseline["max_torque"],345.0,t)
    car.max_rpm = lerpf(baseline["max_rpm"],6300.0,t)
    car.max_clutch_torque = lerpf(baseline["max_clutch_torque"],car.max_clutch_torque_ratio*345.0,t)
    car.max_steering_angle = lerpf(baseline["max_steering_angle"],deg_to_rad(58.0),t)
    car.steering_slip_assist = lerpf(baseline["steering_slip_assist"],1.16,t)
    car.countersteer_assist = lerpf(baseline["countersteer_assist"],0.74,t)
    car.stability_yaw_strength = lerpf(baseline["stability_yaw_strength"],0.64,t)
    car.throttle_speed = lerpf(baseline["throttle_speed"],26.0,t)
    car.front_torque_split = (0.0 if selected_mode==0 else lerpf(0.5,0.12,t))
    car.final_drive = lerpf(stock_final*(low_range if selected_mode>=2 else 1.0),stock_final*1.07,t)
    for snap in wheels:
        var wheel: Wheel = snap["wheel"]
        var x: Vector3 = snap["pos"]
        var front := x.z < 0.0
        var width_ratio := lerpf(1.0,(1.34 if front else 1.53),t)
        wheel.tire_width = float(snap["tire_width"])*width_ratio
        wheel.position.x = x.x+signf(x.x)*0.07*t
        wheel.ackermann = lerpf(float(snap["ack"]),0.015*signf(float(snap["ack"])),t)
        var length := float(snap["spring_length"]) - (0.057 if front else 0.049)*t
        if length != wheel.spring_length:
            wheel.previous_compression = maxf(0.0,wheel.previous_compression+(length-wheel.spring_length)*1000.0)
            wheel.spring_length = length
            wheel.target_position = Vector3.DOWN*(length+wheel.tire_radius)
        wheel.spring_rate = float(snap["spring_rate"])*lerpf(1.0,1.34,t)
        wheel.antiroll = float(snap["antiroll"])*lerpf(1.0,1.6,t)
        for prop: String in ["slow_bump","slow_rebound","fast_bump","fast_rebound"]:
            wheel.set(prop,float(snap[prop])*lerpf(1.0,1.26,t))
        wheel.drift_lateral_scale = lerpf(1.0,1.03 if front else 0.38,t)
        wheel.drift_longitudinal_scale = lerpf(1.0,0.94 if front else 0.88,t)
    if not wheels_retracted:
        sync_visual_wheels()
    _dress(t)
    return active!=was_active

## Use a limited yaw moment, not a velocity override. The wheels still decide
## how fast and where the van slides; the assist only shapes rotation on the pad.
func assist_ground_slide(steer: float, gas: float, brake: float, handbrake: float, reverse: bool) -> void:
    if not active or blend<0.18 or reverse or car.current_gear<=0 or car.get_wheel_contact_count()<3:
        return
    var local := car.global_basis.orthonormalized().transposed()*car.linear_velocity
    var planar := Vector2(local.x,-local.z)
    if planar.y<1.6:
        return
    var speed_weight := smoothstep(2.0,5.5,planar.length())
    var beta := atan2(planar.x,planar.y)
    var demand := smoothstep(0.10,0.68,absf(steer))*smoothstep(0.20,0.80,gas)*(1.0-brake)
    var desired := signf(steer) * (0.53+handbrake*0.08) * demand
    # Feed forward the road turn while damping yaw that would exceed the target slide.
    var expected_yaw := steer * (0.26+0.29*demand)
    var yaw_rate := car.angular_velocity.dot(car.global_basis.y)
    var accel := clampf((desired-beta)*17.0+(expected_yaw-yaw_rate)*3.9,-8.0,8.0)
    car.apply_torque(Vector3.UP*(accel*car.vehicle_inertia.y*blend*speed_weight))
    # Make up some of the speed lost to tire scrub, without accelerating a
    # straight car, supplying power on brakes, or dragging it past the limiter.
    var carry := demand*smoothstep(0.16,0.45,absf(beta))*(1.0-smoothstep(9.0,13.0,planar.length()))
    var velocity_xz := Vector3(car.linear_velocity.x,0.0,car.linear_velocity.z)
    car.apply_central_force(velocity_xz.normalized()*(car.mass*2.7*carry*blend*speed_weight))
