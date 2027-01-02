extends Node3D
## A grounded rigid tow body. The pin transfers load to the van; tyres resist
## sideways motion at the axle, so reversing really bends the combination.
const Layout = preload("res://trailer_layout.gd")
const Art = preload("res://trailer_art.gd")
const EightArt = preload("res://eight_by_eight_art.gd")
const TrailerLamps = preload("res://trailer_lamps.gd")
const TITLES := ["Мотоцикл","Кросскарт","Лодка","Спорткар"]
const LENGTHS := Art.HITCH
const MASSES := [350.0,650.0,490.0,1740.0]
const TYRE_RADIUS := 0.32
const STOP_SPEED := 0.72
const SEARCH_RADIUS := 4.8
const COUPLE_RADIUS := 1.05
const REVERSE_STOP_ANGLE := 1.12
const BALL_YAW_TRAVEL := 1.30
const SURFACE_MASK := 1
const STOCK_BALL := Vector3(0,-0.015,2.37) # the parked vans have a copy of ball and bracket: coded() of art/tools/build_van.py
const TRAILER_LAYER := 4
## Most the trailer is pitched about its rear axle to meet a raised ball (about 23 degrees).
const MAX_COUPLE_PITCH := 0.4
## Parked trailer: drawbar height above the ground, with the wheels and the leg on it.
const PARK_HEIGHT := 0.58
const HUB_HEIGHT := -0.26 # of the wheels on a trailer in its bay
const HOME_RADIUS := 3.0 # m from the axle to its park point
const HOME_ROOM := 6.0 # m around that point that must be empty before a trailer comes back
var car: Vehicle
var attached: RigidBody3D
var trailers: Array[RigidBody3D] = []
var homes: Array[Vector3] = [] # by kind
var joint: Generic6DOFJoint3D
var tyre_hubs: Dictionary = {}
var legs: Dictionary = {}
var trailer_lamps: Dictionary = {}
var tow_bar: Node3D
var stock_bar: MeshInstance3D
var eight_bracket: Node3D

func setup(van: Vehicle, course: Node3D) -> void:
    car = van
    car.collision_mask |= TRAILER_LAYER
    tow_bar = Node3D.new()
    tow_bar.name = "TrailerHitch"
    car.add_child(tow_bar)
    var steel := Color("#272a2a")
    stock_bar = _box_mesh(tow_bar,Vector3(0,-0.05,-0.14),Vector3(0.20,0.12,0.36),steel)
    eight_bracket = Node3D.new()
    eight_bracket.name = "EightBracket"
    tow_bar.add_child(eight_bracket)
    for part: Array in EightArt.hitch_bracket():
        _box_mesh(eight_bracket,part[0],part[1],steel)
    var sphere := SphereMesh.new()
    sphere.radius = 0.047
    sphere.height = 0.094
    _mesh(tow_bar,sphere,Vector3.ZERO,Color("#aeb6b4"))
    for i in Layout.PARKS.size():
        var p: Vector2 = Layout.PARKS[i]
        homes.append(Vector3(p.x,course.sample(p.x,p.y)+PARK_HEIGHT,p.y))
        _spawn(i,homes[i])
    refresh_hitch()

func hitch_offset() -> Vector3:
    if car.eight_by_eight_variant >= 0:
        return EightArt.hitch_point(car.eight_by_eight_variant)
    return STOCK_BALL

func hitch_lift() -> float:
    return hitch_offset().y-STOCK_BALL.y

func refresh_hitch() -> void:
    tow_bar.position = hitch_offset()
    var eight: bool = car.eight_by_eight_variant >= 0
    stock_bar.visible = not eight
    eight_bracket.visible = eight

func ball() -> Vector3:
    return car.to_global(hitch_offset())

func tongue(trailer: RigidBody3D) -> Vector3:
    return trailer.to_global(Vector3(0,0,LENGTHS[int(trailer.get_meta("kind"))]))

func nearest() -> RigidBody3D:
    var candidate: RigidBody3D
    var best := SEARCH_RADIUS
    var b := ball()
    for trailer: RigidBody3D in trailers:
        var d := tongue(trailer).distance_to(b)
        if d < best:
            best = d
            candidate = trailer
    return candidate

func can_hook(trailer: RigidBody3D) -> bool:
    if trailer == null or car.linear_velocity.length() > STOP_SPEED:
        return false
    var gap := tongue(trailer)-ball()
    # The 8x8 ball rides on the frame, higher than any drawbar rests: allow the drawbar to be
    # that much lower than the ball too. The trailer then tilts nose-up on its coupling, like
    # behind any lifted truck. The stock van keeps the plain +-0.37 window.
    var aligned_height := gap.y < 0.37 and gap.y > -0.37-maxf(hitch_lift(),0.0)
    var horizontal := Vector2(gap.x,gap.z).length()
    return aligned_height and ((horizontal < 0.18 and absf(_bend(trailer)) < 1.41) or
        (horizontal <= COUPLE_RADIUS and trailer.global_basis.z.dot(-car.global_basis.z) > 0.66))

func reverse_blocked() -> bool:
    return is_instance_valid(attached) and absf(_bend(attached)) > REVERSE_STOP_ANGLE

func _bend(trailer: RigidBody3D) -> float:
    var basis := trailer.global_basis
    var nose := Vector3(basis.z.x,0,basis.z.z).normalized()
    var forward := Vector3(-car.global_basis.z.x,0,-car.global_basis.z.z).normalized()
    return forward.signed_angle_to(nose,Vector3.UP)

func status(touch: bool) -> String:
    if attached != null:
        if car.current_gear < 0 and reverse_blocked():
            return "Большой угол сцепки · Подай вперёд и выровняй прицеп"
        return ("ПРИЦЕП · %s · Остановись, чтобы отцепить" if car.linear_velocity.length()>STOP_SPEED else ("ПРИЦЕП · %s" if touch else "P — отцепить · %s")) % title(attached)
    var candidate := nearest()
    if candidate == null:
        return ""
    if can_hook(candidate):
        return ("Сцепка готова · " if touch else "P — прицепить · ") + title(candidate)
    return "%s · Подведи фаркоп к дышлу (%.1f м)" % [title(candidate),ball().distance_to(tongue(candidate))]

func title(trailer: RigidBody3D) -> String:
    return TITLES[int(trailer.get_meta("kind"))]

func toggle() -> String:
    if car.linear_velocity.length() > STOP_SPEED:
        return "Остановись, чтобы " + ("отцепить" if attached != null else "прицепить")
    if attached != null:
        var label := title(attached)
        detach()
        return "Прицеп оставлен здесь · " + label
    var candidate := nearest()
    if not can_hook(candidate):
        return "Подай задом: фаркоп машины должен быть рядом с дышлом"
    _connect_hitch(candidate)
    return "Прицеп подключён · " + title(candidate)

func _connect_hitch(trailer: RigidBody3D) -> void:
    var hitch := ball()
    if hitch_lift() > 0.0:
        # The 8x8 ball rides about 0.4 m above any resting drawbar. Lifting the whole trailer by
        # that made it jump up and then slam down on its wheels; pitch it about its rear axle
        # instead, so the wheels stay on the ground and only the drawbar rises to the ball.
        _pitch_to(trailer,hitch.y)
    var gap := hitch-tongue(trailer)
    # Align only the brief final drawbar gap, not the trailer's yaw or pitch.
    var pose := trailer.global_transform
    pose.origin += gap
    trailer.global_transform = pose
    PhysicsServer3D.body_set_state(trailer.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,pose)
    trailer.linear_velocity = car.linear_velocity
    trailer.angular_velocity = Vector3.ZERO
    trailer.freeze = false
    trailer.sleeping = false
    attached = trailer
    var leg: Node3D = legs[trailer]
    leg.hide()
    joint = Generic6DOFJoint3D.new()
    joint.name = "TowBallJoint"
    joint.exclude_nodes_from_collision = true
    add_child(joint)
    joint.global_transform = Transform3D(car.global_basis.orthonormalized(),hitch)
    joint.node_a = joint.get_path_to(car)
    joint.node_b = joint.get_path_to(trailer)
    var bend := _bend(trailer)
    # GodotPhysics' joint reports relative rotation with the opposite sign.
    # Shift the yaw interval by the initial parking angle: bounds are in
    # actual car–trailer heading, not relative to the moment of hitching.
    _limit_axis("x",-0.65,0.65)
    _limit_axis("y",bend-BALL_YAW_TRAVEL,bend+BALL_YAW_TRAVEL)
    _limit_axis("z",-0.52,0.52)

## Turn the frozen trailer about its rear axle (the line through the rear hubs, along its own x)
## until the drawbar is at `height`, or by at most MAX_COUPLE_PITCH. The caller moves it the
## rest of the way.
func _pitch_to(trailer: RigidBody3D, height: float) -> void:
    var rear: Node3D
    for hub: Node3D in tyre_hubs[trailer]:
        if rear == null or hub.position.z < rear.position.z:
            rear = hub
    var pose := trailer.global_transform
    var pivot := pose*Vector3(0,rear.position.y,rear.position.z)
    var axis := pose.basis.x.normalized()
    var arm := tongue(trailer)-pivot
    # The arm turned by t about the axis: along + across*cos(t) + side*sin(t). Solve its height.
    var along := axis*axis.dot(arm)
    var across := arm-along
    var side := axis.cross(arm)
    var reach := Vector2(across.y,side.y).length()
    if reach < 0.01:
        return
    var base := atan2(side.y,across.y)
    var spread := acos(clampf((height-pivot.y-along.y)/reach,-1.0,1.0))
    var up := wrapf(base+spread,-PI,PI)
    var down := wrapf(base-spread,-PI,PI)
    var turn := clampf(up if absf(up) < absf(down) else down,-MAX_COUPLE_PITCH,MAX_COUPLE_PITCH)
    var swing := Basis(axis,turn)
    pose.basis = swing*pose.basis
    pose.origin = pivot+swing*(pose.origin-pivot)
    trailer.global_transform = pose

func _limit_axis(axis: String, angular_min: float, angular_max: float) -> void:
    var set_flag := "set_flag_"+axis
    var set_param := "set_param_"+axis
    joint.call(set_flag,Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT,true)
    joint.call(set_flag,Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT,true)
    joint.call(set_param,Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT,0.0)
    joint.call(set_param,Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT,0.0)
    # In GodotPhysics' 6DOF linear limit, restitution is the position-correction factor
    # (impulse ~ restitution*depth/dt - damping*velocity). At 0 the joint only matched
    # velocities, so any drawbar gap opened by a hard jolt stayed forever: van and trailer
    # landed apart and kept driving together at that offset. 0.5 is Godot's default.
    joint.call(set_param,Generic6DOFJoint3D.PARAM_LINEAR_RESTITUTION,0.5)
    joint.call(set_param,Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT,angular_min)
    joint.call(set_param,Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT,angular_max)
    joint.call(set_param,Generic6DOFJoint3D.PARAM_ANGULAR_FORCE_LIMIT,1.0e8)
    joint.call(set_param,Generic6DOFJoint3D.PARAM_ANGULAR_RESTITUTION,0.0)
    # Fast reverse at full lock overshoots the yaw stop within one 1/120 s step. With the
    # default ERP 0.5 the stop pushed back at 0.5*overshoot/dt (12+ rad/s), bounced the
    # light trailers into the opposite stop and threw both bodies metres into the air.
    joint.call(set_param,Generic6DOFJoint3D.PARAM_ANGULAR_ERP,0.1)

func detach() -> void:
    if attached == null:
        return
    if is_instance_valid(joint):
        remove_child(joint)
        joint.queue_free()
        joint = null
    attached.freeze = true
    attached.linear_velocity = Vector3.ZERO
    attached.angular_velocity = Vector3.ZERO
    _settle(attached)
    var leg: Node3D = legs[attached]
    leg.show()
    trailer_lamps[attached].darken()
    attached = null

## Behind the 8x8's raised ball the drawbar rides about 0.4 m above its parked height. Frozen
## there, the trailer would hang nose-up with its leg in the air, out of the stock van's reach:
## pitch it back down about its rear axle until the drawbar rests on its leg again. A drawbar at
## or below its parked height (the stock van) is left as before.
func _settle(trailer: RigidBody3D) -> void:
    var drawbar := tongue(trailer)
    var ray := PhysicsRayQueryParameters3D.create(drawbar+Vector3.UP,drawbar+Vector3.DOWN*3.0,SURFACE_MASK,[car.get_rid(),trailer.get_rid()])
    var hit := get_world_3d().direct_space_state.intersect_ray(ray)
    if hit.is_empty():
        return
    var parked: float = hit.position.y+PARK_HEIGHT
    if drawbar.y > parked+0.05:
        _pitch_to(trailer,parked)
        PhysicsServer3D.body_set_state(trailer.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,trailer.global_transform)

func at_home(trailer: RigidBody3D) -> bool:
    return _from_home(trailer,trailer.global_position)<=HOME_RADIUS

## True when neither the vehicle nor another trailer stands where this one is parked.
func home_free(trailer: RigidBody3D) -> bool:
    var others: Array[Node3D] = [car]
    others.append_array(trailers)
    return others.all(func(body: Node3D) -> bool: return body==trailer or _from_home(trailer,body.global_position)>HOME_ROOM)

## Whether nothing is coupled or it stands on its wheels.
func upright() -> bool:
    return attached==null or attached.global_basis.y.y>0.87

## Puts an uncoupled trailer where it stood behind the vehicle, a little further back: on a slope the vehicle comes back
## level, and its bumper would reach into the drawbar.
func stand(trailer: RigidBody3D, pose: Transform3D) -> void:
    if trailer == attached:
        return
    trailer.global_transform = Transform3D(pose.basis,pose.origin-pose.basis.z*0.3)
    PhysicsServer3D.body_set_state(trailer.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,trailer.global_transform)
    _settle(trailer)

## Puts an uncoupled trailer back where the game started it: drawbar to +Z, on its leg.
func park_home(trailer: RigidBody3D) -> void:
    if trailer == attached:
        return
    trailer.global_transform = Transform3D(Basis.IDENTITY,homes[int(trailer.get_meta("kind"))])
    PhysicsServer3D.body_set_state(trailer.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,trailer.global_transform)
    for hub: Node3D in tyre_hubs[trailer]:
        hub.position.y = HUB_HEIGHT

func _from_home(trailer: RigidBody3D, p: Vector3) -> float:
    var home := homes[int(trailer.get_meta("kind"))]
    return Vector2(p.x-home.x,p.z-home.z).length()

func _physics_process(dt: float) -> void:
    if not is_instance_valid(attached):
        return
    var body := attached
    var mass_per_tyre := body.mass/float(tyre_hubs[body].size())
    var basis := body.global_basis
    var direct := get_world_3d().direct_space_state
    var service := clampf(car.brake_input,0.0,1.0)
    if service > 0.1 and car.get_wheel_contact_count() >= 2:
        # Keep a loaded combination controllable at parking speeds. Apply
        # service braking through the grounded towing vehicle, not a velocity
        # override; airborne vehicles and uncoupled driving are unaffected.
        var speed := Vector3(car.linear_velocity.x,0,car.linear_velocity.z)
        car.apply_central_force((-speed*8.0).limit_length(2.8)*car.mass*service)
    var com := body.to_global(body.center_of_mass)-body.global_position
    for hub: Node3D in tyre_hubs[body]:
        var center := body.to_global(Vector3(hub.position.x,0.13,hub.position.z))
        var ray := PhysicsRayQueryParameters3D.create(center,center+Vector3.DOWN*0.93,SURFACE_MASK,[car.get_rid(),body.get_rid()])
        # A collapsed joint must not fling the car over its own wheels; the
        # only tyre contacts considered here are static terrain and scenery.
        var hit := direct.intersect_ray(ray)
        if hit.is_empty():
            hub.position.y = move_toward(hub.position.y,-0.41,1.4*dt)
            continue
        var contact: Vector3 = hit.position
        var normal: Vector3 = hit.normal
        if normal.y < 0.38:
            continue
        var arm := contact-body.global_position
        var velocity := body.linear_velocity+body.angular_velocity.cross(arm-com)
        var support := clampf((0.86-center.distance_to(contact))*mass_per_tyre*69.0-velocity.dot(normal)*mass_per_tyre*9.0,0.0,mass_per_tyre*31.0)
        var lateral := (basis.x-normal*basis.x.dot(normal)).normalized()
        var rolling := lateral.cross(normal).normalized()
        var side_force := clampf(-velocity.dot(lateral)*mass_per_tyre*16.0,-support*1.14,support*1.14)
        var rolling_speed := velocity.dot(rolling)
        # Trailer brake follows the service pedal, so a loaded tandem doesn't
        # push the van through a stop. Pure rolling still has low resistance.
        var pedal := maxf(car.brake_input,car.handbrake_input*0.46)
        var brake_limit := support*lerpf(0.09,0.93,pedal)
        # Road radials on the enclosed-hub car carrier roll more freely.
        var free_rolling := 0.14 if int(body.get_meta("kind"))==3 else 0.35
        var rolling_drag := clampf(-rolling_speed*mass_per_tyre*lerpf(free_rolling,24.0,pedal),-brake_limit,brake_limit)
        var friction := (lateral*side_force+rolling*rolling_drag).limit_length(support*1.14)
        body.apply_force(normal*support+friction,arm)
        hub.position.y = clampf(body.to_local(contact+normal*TYRE_RADIUS).y,-0.43,-0.10)
        hub.rotate_x(fmod(rolling_speed*dt/TYRE_RADIUS,TAU))
    # A progressively stiff drawbar stop leaves more than enough angle to back
    # a bay but resists complete jackknifing through the bumper.
    var bend := _bend(body)
    if absf(bend)>1.15:
        var swing_speed := signf(bend)*(body.angular_velocity.y-car.angular_velocity.y)
        var torque := -signf(bend)*body.mass*((absf(bend)-1.15)*32.0+maxf(swing_speed,0.0)*2.8)
        body.apply_torque(Vector3.UP*torque)

func _spawn(kind: int, location: Vector3) -> void:
    var body := RigidBody3D.new()
    body.name = "Trailer"+str(kind+1)
    body.mass = MASSES[kind]
    body.freeze = true
    body.can_sleep = false
    body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
    body.center_of_mass = Vector3(0,0.35 if kind==3 else 0.03,0.15) # slight positive tongue load
    body.angular_damp = 1.08
    body.linear_damp = 0.11
    body.collision_layer = TRAILER_LAYER
    body.collision_mask = SURFACE_MASK | 2 | TRAILER_LAYER
    body.position = location
    body.set_meta("kind",kind)
    add_child(body)
    Art.build(body,kind)
    trailer_lamps[body] = TrailerLamps.attach(body)
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(2.12,0.54,2.50 if kind==0 else 3.32)
    collision.position = Vector3(0,0.12,-0.10)
    if kind==3:
        shape.size = Vector3(2.42,0.20,4.90)
        collision.position = Vector3(0,0.00,-0.25)
        var cargo_hitbox := CollisionShape3D.new()
        var cargo_shape := BoxShape3D.new()
        cargo_shape.size = Vector3(1.71,0.94,4.22)
        cargo_hitbox.shape = cargo_shape
        cargo_hitbox.position = Vector3(0,0.60,-0.35)
        body.add_child(cargo_hitbox)
    collision.shape = shape
    body.add_child(collision)
    var leg := Node3D.new()
    body.add_child(leg)
    _box_mesh(leg,Vector3(0.19,-0.34,LENGTHS[kind]-0.54),Vector3(0.055,0.40,0.055),Color("#8b9490"))
    _box_mesh(leg,Vector3(0.19,-0.545,LENGTHS[kind]-0.54),Vector3(0.14,0.055,0.12),Color("#676e69"))
    legs[body] = leg
    var hubs: Array[Node3D] = []
    var axle_z: Array = [-0.47,0.47] if kind==3 else ([-0.40,0.40] if kind==1 else [0.0])
    for z: float in axle_z:
        var track := 1.125 if kind==3 else .95
        for x: float in [-track,track]:
            var hub := Node3D.new()
            hub.position = Vector3(x,HUB_HEIGHT,z)
            body.add_child(hub)
            _wheel(hub,TYRE_RADIUS,0.23,Color("#262a2b"))
            _wheel(hub,0.166,0.238,Color("#9aa4a2"))
            _wheel(hub,0.079,0.257,Color("#565e61"))
            for k in 6:
                var a := TAU*float(k)/6.0
                _box_mesh(hub,Vector3(signf(x)*0.121,0.115*cos(a),0.115*sin(a)),Vector3(0.018,0.038,0.025),Color("#40484b"))
            hubs.append(hub)
    tyre_hubs[body] = hubs
    trailers.append(body)

func _wheel(parent: Node3D, radius: float, width: float, color: Color) -> void:
    var tube := CylinderMesh.new()
    tube.top_radius = radius
    tube.bottom_radius = radius
    tube.height = width
    tube.radial_segments = 24
    _mesh(parent,tube,Vector3.ZERO,color).rotation.z = PI*0.5

func _box_mesh(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
    var cube := BoxMesh.new()
    cube.size = size
    return _mesh(parent,cube,at,color)

func _mesh(parent: Node3D, source: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 0.74
    node.material_override = material
    node.mesh = source
    node.position = at
    parent.add_child(node)
    return node
