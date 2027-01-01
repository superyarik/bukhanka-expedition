extends Node
## Fictional hover mode for free roaming. The ground vehicle solver remains untouched.
const HOVER_START := 3.7
const MAX_HEIGHT := 115.0
const REST_AXLE := 0.60
const AIR_SPEED := 24.0
const FALL_GRAVITY := 9.81
const FLARE_DECEL := 32.0
const FLARE_PROFILE_DECEL := 24.0
const CRAWL_HEIGHT := 0.88
const DROP_MIN_HEIGHT := 2.0
## With the engines out the van turns as a free body. Numbers per unit of mass, body axes (x right,
## y up, z back): a box 1.9 x 1.9 x 4.4 m, air drag gathered at a point behind the heavy nose.
const CENTRE := Vector3(0,0.85,0)
const INERTIA := Vector3(1.91,1.93,0.61)
const AIR_GRIP := Vector3(0.050,0.065,0.018)   # side, belly, nose
const AIR_ARM := Vector3(0,0.12,0.55)
const SPIN_DAMP := Vector3(0.030,0.030,0.008)
const SPIN_LIMIT := 9.0
const CUT_KICK := Vector3(-0.35,0.25,0.9)      # rad/s: the pods never die in the same instant
const LEVEL_RATE := 7.5                        # rad/s: how stiff the stabiliser pulls the van level
const LEVEL_ENOUGH := 0.2                      # rad: the wheels come down only when the van is this level
const LEVEL_TIME := 0.32                       # seconds of fall the stabiliser gets before the braking
const ROLL_OUT := Vector2(3.0,7.0)             # m/s: the van touches down rolling, no slower and no faster
const TOUCH_SINK := 1.0                        # m/s down at the moment the wheels meet the ground
const FLARE_ROOM := 0.35                       # the braking ends this high; the rest is the steady sink
## `gear_tuck` runs 0..1: the wheels lie flat at FOLDED, the thrusters light from IGNITION on.
const FOLDED := 0.72
const IGNITION := 0.80
## The wheels start to fold above the first height and are put down again below the second;
## the automatic landing waits at GEAR_HOLD until they stand upright.
const GEAR_UP_HEIGHT := 0.75
const GEAR_DOWN_HEIGHT := 2.6
const GEAR_HOLD := 0.95
## An engine-off drop brakes on the relit thrusters first and swaps to the wheels this low.
const DROP_GEAR_HEIGHT := 5.0
const UNLIT_CLIMB := 1.5
# The clearance box `sweep` is centred this high above the axle line.
const SWEEP_CENTER := 0.93
# Free air needed above the car to take off: a hangar vault, a garage or any shelter
# closer than this keeps the vehicle on its wheels.
const ROOF_REACH := 12.0
# Four short, broad pools share roughly the world-light budget of the
# 1.9-energy rear stop lamp, rather than acting like extra headlamps.
const ENGINE_SPILL_PEAK := 0.47
const ENGINE_SPILL_RANGE := 7.3

var body: Vehicle
var course: Node3D
var bounds: Rect2
var fx: Node3D
var active := false
var landing := false
var engine_cut := false
var drop_flare := false
var engine_power := 1.0
var glow_material: StandardMaterial3D
var velocity := Vector3.ZERO
var yaw := 0.0
var terrain_y := 0.0
var lift_to := 0.0
var height_age := 0.0
var drawing_time := 0.0
var thrust_discs: Array[Node3D] = []
var nozzles: Array[Node3D] = []
var strips: Node3D
var smoke: CPUParticles3D
var pod_home: Array[Vector3] = []
var core_material: StandardMaterial3D
var jet_material: StandardMaterial3D
static var _turbine_image: ImageTexture
static var _jet_image: ImageTexture
var steamed := false # this landing has blown its smoke
var burst := 0.0 # ignition flash, 1 fading to 0
var engine_spills: Array[SpotLight3D] = []
var prior_freeze := RigidBody3D.FREEZE_MODE_STATIC
var sweep := BoxShape3D.new()
var gear_tuck := 0.0
var gear_home: Array[Transform3D] = []
var gear_process: Array[bool] = []
var gear_visible: Array[bool] = []
var gear_pod: Array[int] = [] # which pod each wheel folds onto
var art: Node3D
var flight_pitch := 0.0
var flight_roll := 0.0
## Attitude over the level, yawed frame of the body, and its rate in body axes. Powered flight sets
## it from pitch and roll; with the engines out it is a free rotation.
var tumble := Basis.IDENTITY
var spin := Vector3.ZERO
## What the skin, the pods, the folded wheels and the lamp beams are turned by, in body space.
var tilt := Transform3D.IDENTITY
var art_home := Transform3D.IDENTITY
var pivot := 0.0                   # 0 turns about the axle line, 1 about the centre of mass
var drops := 0
var roll_out := Vector3.ZERO       # velocity the van keeps when a drop ends on the wheels
# Set per vehicle by configure(): half the wheel width and the rim radius, which place and size
# the nozzle on a folded wheel, and the half-extents of the rectangle sampled before touchdown.
var nozzle_face := 0.0
var nozzle_rim := 0.0
var footprint := Vector2.ZERO
var profile_key := []

func setup(vehicle: Vehicle, landscape: Node3D, area: Rect2) -> void:
    body = vehicle
    course = landscape
    bounds = area.grow(-5.0)

## Fits the hover kit to the current vehicle; `lab.gd` passes `EightArt.flight_profile`.
## Rebuilds `fx` with a thruster under every folded wheel (`pods` are the folded wheel centres) and neon strips along `sweep_size`, keeps `art_node`
## to bank in flight, and stores the nozzle size and the landing footprint. The same values
## again keep the existing kit. `spills` lists the pod indices with a ground light (the
## per-object light budget is 8); empty means none. Call it on the ground: `lab.gd` ends a flight before a swap.
func configure(art_node: Node3D, pods: Array[Vector3], sweep_size: Vector3, face: float, rim: float, landing_footprint: Vector2, spills: Array[int] = []) -> void:
    var key := [art_node,pods,spills,sweep_size,face,rim,landing_footprint]
    if key == profile_key and is_instance_valid(fx):
        return
    profile_key = key
    art = art_node
    sweep.size = sweep_size
    nozzle_face = face
    nozzle_rim = rim
    footprint = landing_footprint
    _make_fx(pods,sweep_size,spills)

func _cover(color: Color, glow: bool) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = 0.45
    mat.metallic = 0.47 if not glow else 0.0
    if glow:
        mat.emission_enabled = true
        mat.emission = Color("#38d8ff")
        mat.emission_energy_multiplier = 1.65
        if color.a < 1.0:
            mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
            mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    return mat

func _part(parent: Node3D, mesh: Mesh, position: Vector3, mat: Material) -> MeshInstance3D:
    var n := MeshInstance3D.new()
    n.mesh = mesh
    n.material_override = mat
    n.position = position
    n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(n)
    return n

func _make_fx(pods: Array[Vector3], sweep_size: Vector3, spills: Array[int]) -> void:
    if is_instance_valid(fx):
        body.remove_child(fx)
        fx.queue_free()
    thrust_discs.clear()
    nozzles.clear()
    pod_home.assign(pods)
    engine_spills.clear()
    fx = Node3D.new()
    fx.name = "CyberHoverPads"
    body.add_child(fx)
    var neon := _cover(Color("#61dbf6"),true)
    glow_material=neon
    jet_material = _cover(Color(0.20,0.72,1.0,0.23),true)
    jet_material.albedo_texture = _jet_fade()
    jet_material.emission_enabled = false
    jet_material.cull_mode = BaseMaterial3D.CULL_DISABLED
    core_material = _cover(Color(1.0,1.0,1.0,0.95),true)
    core_material.albedo_texture = _turbine()
    core_material.emission_enabled = false
    core_material.cull_mode = BaseMaterial3D.CULL_DISABLED
    var core := QuadMesh.new()
    core.size = Vector2.ONE*nozzle_rim*2.0
    core.orientation = PlaneMesh.FACE_Y
    var ring := TorusMesh.new()
    ring.inner_radius = nozzle_rim*0.94
    ring.outer_radius = nozzle_rim*1.12
    ring.rings = 24
    ring.ring_segments = 7
    var plume := CylinderMesh.new()
    plume.height = 0.78
    plume.top_radius = nozzle_rim*0.80
    plume.bottom_radius = nozzle_rim*0.55
    plume.radial_segments = 12
    plume.cap_top = false
    plume.cap_bottom = false
    for i in pods.size():
        # The pod is the centre of the folded wheel; the nozzle sits on its lower, outer face.
        var pod := Node3D.new()
        pod.position = pods[i]
        fx.add_child(pod)
        var nozzle := Node3D.new()
        nozzle.position = Vector3(0,-nozzle_face,0)
        pod.add_child(nozzle)
        nozzles.append(nozzle)
        _part(nozzle,ring,Vector3.ZERO,neon)
        _part(nozzle,core,Vector3(0,-0.012,0),core_material)
        thrust_discs.append(_part(nozzle,plume,Vector3(0,-0.39,0),jet_material))
        if i in spills:
            _make_engine_spill(nozzle)
    # Side strips just outside the clearance box, a quarter of its length
    # (the stock van: x ±0.935, 1.0 m). They light up together with the nozzles.
    strips = Node3D.new()
    fx.add_child(strips)
    var rail := sweep_size.x*0.5+0.06
    for x in [-rail,rail]:
        var strip := BoxMesh.new()
        strip.size = Vector3(0.031,0.027,sweep_size.z*0.25)
        _part(strips,strip,Vector3(x,0.13,0.02),neon)
    fx.hide()
    if not is_instance_valid(smoke):
        smoke = _make_smoke()
        body.add_child(smoke)

## Lets a jet dissolve towards its lower end; the side of a CylinderMesh uses the upper half of the UVs.
static func _jet_fade() -> ImageTexture:
    if _jet_image == null:
        var image := Image.create_empty(4,64,false,Image.FORMAT_RGBA8)
        for y in 64:
            for x in 4:
                image.set_pixel(x,y,Color(1,1,1,1.0-smoothstep(0.05,0.47,y/63.0)))
        _jet_image = ImageTexture.create_from_image(image)
    return _jet_image

## White-hot wheel disc with darker radial fins, so a lit rim still reads as a wheel.
static func _turbine() -> ImageTexture:
    if _turbine_image == null:
        var size := 96
        var image := Image.create_empty(size,size,true,Image.FORMAT_RGBA8)
        for y in size:
            for x in size:
                var p := Vector2(x+0.5,y+0.5)/size*2.0-Vector2.ONE
                var r := p.length()
                var fin := 0.72+0.28*cos(p.angle()*20.0) if r>0.30 else 1.0
                var tint := Color(0.42,0.86,1.0).lerp(Color.WHITE,fin*(1.0-0.35*r))
                tint.a = fin*(1.0-smoothstep(0.93,1.0,r))
                image.set_pixel(x,y,tint)
        image.generate_mipmaps()
        _turbine_image = ImageTexture.create_from_image(image)
    return _turbine_image

## One burst of ground smoke: at ignition and again just before the wheels touch down.
func _make_smoke() -> CPUParticles3D:
    var puff := CPUParticles3D.new()
    puff.name = "HoverSmoke"
    puff.emitting = false
    puff.one_shot = true
    puff.explosiveness = 0.82
    puff.amount = 44
    puff.lifetime = 1.5
    puff.local_coords = false
    puff.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
    puff.emission_box_extents = Vector3(1.0,0.05,1.6)
    puff.direction = Vector3.RIGHT
    puff.spread = 180.0
    puff.flatness = 0.86
    puff.gravity = Vector3(0,0.35,0)
    puff.damping_min = 1.2
    puff.damping_max = 2.4
    puff.initial_velocity_min = 1.0
    puff.initial_velocity_max = 3.2
    puff.scale_amount_min = 1.0
    puff.scale_amount_max = 2.3
    var fade := Gradient.new()
    fade.offsets = PackedFloat32Array([0.0,0.15,1.0])
    fade.colors = PackedColorArray([Color(1,1,1,0),Color(1,1,1,0.75),Color(1,1,1,0)])
    puff.color_ramp = fade
    var sprite := QuadMesh.new()
    sprite.size = Vector2(0.8,0.62)
    var material := StandardMaterial3D.new()
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES # these puffs do not turn: one shader with the smoke of the train
    # A billboard drops the scale, and unborn particles (scale 0) then show as a black disc.
    material.billboard_keep_scale = true
    material.vertex_color_use_as_albedo = true
    var mask := GradientTexture2D.new()
    mask.fill = GradientTexture2D.FILL_RADIAL
    mask.fill_from = Vector2(0.5,0.5)
    mask.fill_to = Vector2(1.0,0.5)
    var soft := Gradient.new()
    soft.offsets = PackedFloat32Array([0.0,0.35,1.0])
    soft.colors = PackedColorArray([Color(0.88,0.91,0.93,0.55),Color(0.84,0.88,0.91,0.32),Color(1,1,1,0)])
    mask.gradient = soft
    material.albedo_texture = mask
    sprite.material = material
    puff.mesh = sprite
    puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    return puff

func _blow_smoke() -> void:
    smoke.global_position = Vector3(body.global_position.x,terrain_y+0.15,body.global_position.z)
    smoke.restart()

func _make_engine_spill(pod: Node3D) -> void:
    var spill := SpotLight3D.new()
    spill.name = "EngineSpill"
    spill.position = Vector3(0,-0.17,0)
    spill.rotation.x = -PI * 0.5
    spill.light_color = Color("#38b9ff")
    spill.light_energy = 0.0
    spill.light_specular = 0.32
    spill.spot_range = ENGINE_SPILL_RANGE
    spill.spot_attenuation = 0.82
    spill.spot_angle = 49.0
    spill.spot_angle_attenuation = 1.25
    spill.shadow_enabled = false
    spill.hide()
    pod.add_child(spill)
    engine_spills.append(spill)

func sync_engine_spill(night_blend: float) -> void:
    # Fade with the same deployment state as the rest of the hover kit,
    # including the reverse transition before landing. Daytime neon meshes
    # are left alone; only the real illumination is night-gated.
    var deploy := ignition() if active else 0.0
    var strength := ENGINE_SPILL_PEAK * smoothstep(0.0,0.52,night_blend) * deploy * engine_power
    var lit := strength > 0.015
    for spill in engine_spills:
        spill.visible = lit
        spill.light_energy = strength if lit else 0.0

func _ground(x: float,z: float) -> float:
    # Start just above the clearance box: a roof or a vault ceiling over the car is never ground.
    var sid := Vector3(x,body.global_position.y+SWEEP_CENTER+sweep.size.y*0.5+0.6,z)
    var q := PhysicsRayQueryParameters3D.create(sid,Vector3(x,-190.0,z),1,[body.get_rid()])
    var hit := body.get_world_3d().direct_space_state.intersect_ray(q)
    return hit["position"].y if not hit.is_empty() else course.sample(x,z)

func _landing_surface_at(p: Vector3) -> Vector2:
    var front := Vector3.FORWARD.rotated(Vector3.UP,yaw)
    var side := Vector3.RIGHT.rotated(Vector3.UP,yaw)
    var levels: Array[float] = [_ground(p.x,p.z)]
    for x in [-footprint.x,footprint.x]:
        for z in [-footprint.y,footprint.y]:
            var at: Vector3 = p + side*x + front*z
            levels.append(_ground(at.x,at.z))
    return Vector2(levels.min(),levels.max())

func _landing_surface() -> Vector2:
    return _landing_surface_at(body.global_position)

## False under a roof: something solid less than ROOF_REACH above the clearance box.
func can_start() -> bool:
    var space := body.get_world_3d().direct_space_state
    var half := Vector2(sweep.size.x,sweep.size.z)*0.5
    for x in [-half.x,0.0,half.x]:
        for z in [-half.y,0.0,half.y]:
            var from := body.to_global(Vector3(x,SWEEP_CENTER,z))
            var q := PhysicsRayQueryParameters3D.create(from,from+Vector3.UP*(ROOF_REACH+sweep.size.y*0.5),1,[body.get_rid()])
            if not space.intersect_ray(q).is_empty():
                return false
    return true

func altitude() -> float:
    return maxf(0.0,body.global_position.y - terrain_y - REST_AXLE)

func start() -> void:
    var forward := -body.global_basis.z
    yaw = atan2(-forward.x,-forward.z)
    var p := body.global_position
    terrain_y = _ground(p.x,p.z)
    lift_to = maxf(p.y+2.6,terrain_y+HOVER_START)
    height_age = 0.0
    velocity = body.linear_velocity.limit_length(AIR_SPEED)
    velocity.y = maxf(0.0,velocity.y)
    body.linear_velocity = Vector3.ZERO
    body.angular_velocity = Vector3.ZERO
    prior_freeze = body.freeze_mode
    body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
    body.freeze = true
    body.set_physics_process(false)
    body.throttle_input = 0.0
    gear_home.clear()
    gear_process.clear()
    gear_visible.clear()
    gear_pod.clear()
    for wheel: Wheel in body.wheel_array:
        wheel.spin = 0.0
        gear_home.append(wheel.wheel_node.transform)
        gear_process.append(wheel.is_processing())
        gear_visible.append(wheel.wheel_node.visible)
        gear_pod.append(_nearest_pod(wheel.position))
        wheel.set_process(false)
    gear_tuck = 0.0
    flight_pitch = 0.0
    flight_roll = 0.0
    if is_instance_valid(art):
        art_home = art.transform
    tumble = Basis.IDENTITY
    spin = Vector3.ZERO
    tilt = Transform3D.IDENTITY
    pivot = 0.0
    roll_out = Vector3.ZERO
    active = true
    landing = false
    engine_cut=false
    drop_flare=false
    engine_power=1.0
    glow_material.emission_energy_multiplier=1.65
    burst = 0.0
    fx.transform = Transform3D.IDENTITY
    fx.show()
    _pose_gear()
    sync_engine_spill(0.0)

func _nearest_pod(p: Vector3) -> int:
    var best := 0
    for i in pod_home.size():
        if Vector2(p.x-pod_home[i].x,p.z-pod_home[i].z).length()<Vector2(p.x-pod_home[best].x,p.z-pod_home[best].z).length():
            best = i
    return best

func stop() -> void:
    if not active:
        return
    active = false
    landing = false
    engine_cut=false
    drop_flare=false
    engine_power=0.0
    fx.hide()
    sync_engine_spill(0.0)
    fx.transform = Transform3D.IDENTITY
    tumble = Basis.IDENTITY
    spin = Vector3.ZERO
    tilt = Transform3D.IDENTITY
    pivot = 0.0
    if is_instance_valid(art):
        art.transform = art_home
    for i in body.wheel_array.size():
        var wheel: Wheel = body.wheel_array[i]
        wheel.wheel_node.transform = gear_home[i]
        wheel.wheel_node.visible = gear_visible[i]
        wheel.set_process(gear_process[i])
    gear_tuck = 0.0
    velocity = Vector3.ZERO
    body.freeze = false
    body.freeze_mode = prior_freeze
    body.sleeping = false
    body.set_physics_process(true)

func toggle_landing() -> void:
    if engine_cut or drop_flare:
        return
    landing = not landing
    steamed = false
    height_age = 0.0
    if not landing:
        lift_to = -INF

## The order of the film time machine: lift on upright wheels, lay all wheels flat at once (top edge
## outwards, so the rim faces the ground), and only then light the rims as thrusters. Landing runs it
## backwards: thrusters out in the air, wheels upright, touchdown on the wheels.
func _update_landing_gear(dt: float) -> void:
    var extending := landing and altitude() < (DROP_GEAR_HEIGHT if drop_flare else GEAR_DOWN_HEIGHT) and (not drop_flare or lean() < LEVEL_ENOUGH)
    var requested := 0.0 if extending or (not landing and altitude()<GEAR_UP_HEIGHT) else 1.0
    var before := gear_tuck
    gear_tuck = move_toward(gear_tuck,requested,dt*(1.9 if drop_flare else (0.85 if extending else 1.0)))
    if before<IGNITION and gear_tuck>=IGNITION and not engine_cut:
        burst = 1.0
        if altitude()<5.0:
            _blow_smoke()
    burst = move_toward(burst,0.0,dt*1.5)

## 0 until the wheels lie flat, 1 with the thrusters at full power.
func ignition() -> float:
    return smoothstep(IGNITION,1.0,gear_tuck)

func _pose_gear() -> void:
    var fold := smoothstep(0.0,FOLDED,gear_tuck)
    for i in body.wheel_array.size():
        var wheel: Wheel = body.wheel_array[i]
        var home := wheel.transform*gear_home[i]
        var side := signf(wheel.position.x)
        var straight := Basis(Vector3.UP,-(wheel.rotation.y+wheel.visual_steer)*fold)
        var lay := Basis(Vector3.FORWARD,side*PI*0.5*fold)
        var pose := Transform3D(lay*straight*home.basis,home.origin.lerp(pod_home[gear_pod[i]],fold))
        wheel.wheel_node.transform = wheel.transform.affine_inverse()*tilt*pose
    var lit := ignition()
    for nozzle in nozzles:
        nozzle.visible = lit>0.0 and engine_power>0.015
    strips.visible = lit>0.0

func _animate_attitude(dt: float, drive: float, steer: float, old_velocity: Vector3) -> void:
    var forward := -body.global_basis.z
    var acceleration := (velocity-old_velocity).dot(forward)/maxf(dt,0.001)
    var speed := Vector2(velocity.x,velocity.z).length()
    var envelope := smoothstep(0.7,2.3,altitude())
    var target_pitch := clampf(-acceleration*0.015 - drive*0.037,-0.23,0.16)
    var target_roll := steer*lerpf(0.10,0.24,smoothstep(0.0,17.0,speed))
    var damping := 1.0-exp(-5.4*dt)
    var controls := 0.0 if landing else envelope
    var before := Vector2(flight_pitch,flight_roll)
    flight_pitch = lerpf(flight_pitch,target_pitch*controls,damping)
    flight_roll = lerpf(flight_roll,target_roll*controls,damping)
    tumble = Basis.from_euler(Vector3(flight_pitch,0,flight_roll))
    # Kept for the moment the engines are cut: the van goes on turning the way it was.
    spin = Vector3((flight_pitch-before.x)/maxf(dt,0.001),steer*1.11,(flight_roll-before.y)/maxf(dt,0.001))
    pivot = move_toward(pivot,0.0,dt*2.5)
    _apply_tilt()

## Radians between the van's own up and the sky.
func lean() -> float:
    return tumble.y.angle_to(Vector3.UP)

func _apply_tilt() -> void:
    var centre := CENTRE*pivot
    tilt = Transform3D(tumble,centre-tumble*centre)
    if is_instance_valid(art):
        art.transform = tilt*art_home
    fx.transform = tilt

func _turn(dt: float) -> void:
    spin = spin.limit_length(SPIN_LIMIT)
    var angle := spin.length()*dt
    if angle > 0.000001:
        tumble = (tumble*Basis(spin.normalized(),angle)).orthonormalized()

## Free rotation with the engines out: Euler's equations for a box, and the air that pushes on the
## tail. The nose is heavy, so the van falls nose first and swings about that like a dart.
func _tumble(dt: float) -> void:
    var air := (Basis(Vector3.UP,yaw)*tumble).inverse()*velocity
    var push := -AIR_GRIP*air*air.length()
    var torque := AIR_ARM.cross(push)-SPIN_DAMP*spin*air.length()
    spin += (torque-spin.cross(INERTIA*spin))/INERTIA*dt
    _turn(dt)

## The stabiliser: a critically damped pull back to level.
func _level(dt: float) -> void:
    var q := tumble.get_rotation_quaternion()
    if q.w < 0.0:
        q = -q
    var error := Vector3(q.x,q.y,q.z)
    if error.length() > 0.00001:
        error = error.normalized()*2.0*acos(clampf(q.w,-1.0,1.0))
    spin += (-LEVEL_RATE*LEVEL_RATE*error-2.0*LEVEL_RATE*spin)*dt
    _turn(dt)

## Where the nose will look once the van is level: along the flight, or where the nose looks now.
func _pick_heading(flat: Vector3) -> void:
    var world := Basis(Vector3.UP,yaw)*tumble
    var nose := -world.z
    nose.y = 0.0
    var heading := yaw
    if flat.length() > ROLL_OUT.x:
        heading = atan2(-flat.x,-flat.z)
    elif nose.length() > 0.35:
        heading = atan2(-nose.x,-nose.z)
    tumble = (Basis(Vector3.UP,heading).inverse()*world).orthonormalized()
    yaw = heading

func _safe_motion(at: Vector3, displacement: Vector3, basis: Basis) -> Vector3:
    if displacement.is_zero_approx():
        return Vector3.ZERO
    var q := PhysicsShapeQueryParameters3D.new()
    q.shape = sweep
    q.transform = Transform3D(basis,at+Vector3.UP*SWEEP_CENTER)
    q.collision_mask = 1
    q.exclude = [body.get_rid()]
    q.motion = displacement
    q.margin = 0.018
    var fractions := body.get_world_3d().direct_space_state.cast_motion(q)
    if fractions.size() > 0 and fractions[0] < 0.99:
        var fraction := maxf(0.0,fractions[0]-0.04)
        if absf(displacement.y) > 0.001:
            velocity.y *= fraction
        velocity.x *= 0.30
        velocity.z *= 0.30
        return displacement*fraction
    return displacement

# 0 flying; 1 touchdown; 2 landing rejected on a surface too uneven for wheels.
func step(dt: float, drive: float, steer: float, lift: float) -> int:
    if engine_cut or drop_flare:
        return _step_drop(dt)
    var p := body.global_position
    var prior_velocity := velocity
    var result := 0
    height_age -= dt
    if height_age <= 0.0:
        height_age = 0.075 if landing else 0.08
        if landing:
            var sample := _landing_surface()
            terrain_y = sample.y
            if sample.y - sample.x > 0.55 and altitude() < 4.1:
                landing = false
                velocity.y = maxf(velocity.y,0.0)
                lift_to = maxf(p.y,terrain_y+3.0)
                result = 2
        else:
            terrain_y = _ground(p.x,p.z)
    _update_landing_gear(dt)
    if not landing:
        yaw = wrapf(yaw + steer*dt*1.11,-PI,PI)
    var frame := Basis(Vector3.UP,yaw)
    var front := -frame.z
    var target_xy := Vector3.ZERO if landing else front * drive*(AIR_SPEED if drive >= 0.0 else 8.0)
    var flat := Vector3(velocity.x,0,velocity.z).move_toward(target_xy,(15.0 if landing else 10.5)*dt)
    velocity.x = flat.x
    velocity.z = flat.z
    var goal_y := 0.0
    if landing:
        lift_to = -INF
        var distance := p.y - (terrain_y+REST_AXLE)
        if flat.length() < 2.4:
            var upright := gear_tuck <= 0.02
            goal_y = -clampf((distance-(0.0 if upright else GEAR_HOLD))*2.7,0.24 if upright else 0.0,4.25)
            if upright and distance<0.45 and not steamed:
                steamed = true
                _blow_smoke()
        if distance <= 0.11 and flat.length() < 0.7 and gear_tuck <= 0.02:
            body.global_transform = Transform3D(frame,Vector3(p.x,terrain_y+REST_AXLE,p.z))
            return 1
    elif p.y < lift_to-0.10:
        goal_y = clampf((lift_to-p.y)*2.8,0.4,4.2 if gear_tuck>=IGNITION else UNLIT_CLIMB)
    else:
        lift_to = -INF
        goal_y = lift * (7.4 if lift >= 0.0 else 5.2)
        var minimum := terrain_y+REST_AXLE+0.88
        if p.y < minimum+0.38:
            goal_y = maxf(goal_y,clampf((minimum+0.38-p.y)*3.2,0.0,5.5))
        if p.y > terrain_y+MAX_HEIGHT-0.5:
            goal_y = minf(goal_y,0.0)
    velocity.y = move_toward(velocity.y,goal_y,11.0*dt)
    var d := velocity*dt
    var gx := clampf(p.x+d.x,bounds.position.x,bounds.end.x)
    var gz := clampf(p.z+d.z,bounds.position.y,bounds.end.y)
    if not is_equal_approx(gx,p.x+d.x): velocity.x = 0.0
    if not is_equal_approx(gz,p.z+d.z): velocity.z = 0.0
    d.x = gx-p.x
    d.z = gz-p.z
    d.y = maxf(d.y,terrain_y+REST_AXLE-p.y)
    d.y = minf(d.y,maxf(0.0,terrain_y+MAX_HEIGHT-p.y))
    body.global_transform = Transform3D(frame,p+_safe_motion(p,d,frame))
    _animate_attitude(dt,drive,steer,prior_velocity)
    _animate_thrust(dt,drive,lift)
    return result

func begin_engine_drop() -> bool:
    if not active or landing or engine_cut or drop_flare:
        return false
    var p := body.global_position
    terrain_y = _landing_surface_at(p).y
    if altitude()<DROP_MIN_HEIGHT:
        return false
    engine_cut=true
    drop_flare=false
    lift_to=-INF
    height_age=0.0
    drops += 1
    # The kick goes the way the van already banks; from level flight it changes side every time.
    var way := signf(flight_roll) if absf(flight_roll) > 0.02 else (1.0 if drops%2 == 1 else -1.0)
    spin += CUT_KICK*Vector3(1.0,way,way)
    return true

func _animate_thrust(dt: float, drive: float, lift: float) -> void:
    drawing_time+=dt
    engine_power=move_toward(engine_power,0.0 if engine_cut else 1.0,dt*(13.0 if engine_cut else 7.5))
    glow_material.emission_enabled=engine_power>0.015
    glow_material.emission_energy_multiplier=(1.65+2.5*burst)*engine_power
    var lit := ignition()
    core_material.albedo_color.a = 0.95*lit*engine_power
    # The ignition is a white flash that cools down to the steady blue jet.
    jet_material.albedo_color = Color(0.20,0.72,1.0,0.42).lerp(Color(1.0,0.97,0.90,1.0),smoothstep(0.0,0.75,burst))
    glow_material.albedo_color=Color("#344652").lerp(Color("#61dbf6"),engine_power)
    var deployment:=smoothstep(0.16,1.1,altitude())
    for i in thrust_discs.size():
        thrust_discs[i].visible=engine_power>0.015 and lit>0.0
        thrust_discs[i].scale.y=maxf(0.04,(lerpf(0.18,0.77,deployment) + 0.09*sin(drawing_time*18.0+i*1.37) + 0.24*maxf(0.0,lift) + 0.12*absf(drive) + 1.7*burst)*engine_power*lit)
        var wide := 1.0+0.75*burst
        thrust_discs[i].scale.x = wide
        thrust_discs[i].scale.z = wide
        thrust_discs[i].position.y = -0.39*thrust_discs[i].scale.y
    _pose_gear()

func _step_drop(dt: float) -> int:
    var p:=body.global_position
    var flat:=Vector3(velocity.x,0,velocity.z)
    var v_down:=maxf(0.0,-velocity.y)
    # Use predicted stopping distance, not a fixed height: a faster dive must light the pods
    # earlier. Reserve room for the stabiliser, the gear and the steady sink.
    var trigger:=maxf(2.3,v_down*v_down/(2.0*FLARE_PROFILE_DECEL)+2.15+v_down*(0.095+LEVEL_TIME))
    var surface:=_landing_surface_at(p)
    var lookahead:=p+flat*minf(0.52,flat.length()/44.0)
    var forward_level:=_ground(lookahead.x,lookahead.z)
    terrain_y=surface.y
    if engine_cut and p.y-maxf(terrain_y,forward_level)-REST_AXLE<=trigger:
        engine_cut=false
        drop_flare=true
        landing=true
        burst=1.0
        _pick_heading(flat)
    var frame:=Basis(Vector3.UP,yaw)
    var gap:=p.y-terrain_y-REST_AXLE
    if drop_flare:
        # The pods kill the drift across the van and keep a little of the run along it.
        var front:=-frame.z
        flat=flat.move_toward(front*clampf(flat.dot(front),ROLL_OUT.x,ROLL_OUT.y),28.0*dt)
        # Reject ledges/roofs instead of handing them off as a road surface.
        if gap<2.8 and (surface.y-surface.x>0.50 or terrain_y-course.sample_under(p)>0.88):
            engine_cut=false
            drop_flare=false
            landing=false
            velocity=Vector3.ZERO
            lift_to=maxf(p.y,terrain_y+HOVER_START)
            height_age=0.0
            # Powered flight takes the attitude over from where the stabiliser has brought it.
            var held:=tumble.get_euler()
            flight_pitch=held.x
            flight_roll=held.z
            _animate_thrust(dt,0.0,1.0)
            return 2
        _level(dt)
        var ready:=gear_tuck<=0.025 and lean()<LEVEL_ENOUGH*0.5
        var allowed:=maxf(TOUCH_SINK,sqrt(2.0*FLARE_PROFILE_DECEL*maxf(0.0,gap-FLARE_ROOM)))
        if gap<FLARE_ROOM and not ready:
            allowed=0.0      # wait just above the ground until the wheels are down
        if -velocity.y>allowed:
            velocity.y=move_toward(velocity.y,-allowed,FLARE_DECEL*dt)
        else:
            velocity.y=maxf(-allowed,velocity.y-FALL_GRAVITY*0.35*dt)
        if gap<=0.035 and ready:
            roll_out=flat
            tumble=Basis.IDENTITY
            body.global_transform=Transform3D(frame,Vector3(p.x,terrain_y+REST_AXLE,p.z))
            return 1
    else:
        flat=flat.move_toward(Vector3.ZERO,0.55*dt)
        velocity.y=maxf(-48.0,velocity.y-FALL_GRAVITY*dt)
        pivot=move_toward(pivot,1.0,dt*2.5)
        _tumble(dt)
    velocity.x=flat.x
    velocity.z=flat.z
    _update_landing_gear(dt)
    var d:=velocity*dt
    var gx:=clampf(p.x+d.x,bounds.position.x,bounds.end.x)
    var gz:=clampf(p.z+d.z,bounds.position.y,bounds.end.y)
    if absf(gx-p.x-d.x)>0.001: velocity.x=0.0
    if absf(gz-p.z-d.z)>0.001: velocity.z=0.0
    d.x=gx-p.x
    d.z=gz-p.z
    d.y=minf(d.y,maxf(0.0,terrain_y+MAX_HEIGHT-p.y))
    # Never under the ground, also when it rises under a van that still runs forward.
    d.y=maxf(d.y,-gap)
    body.global_transform=Transform3D(frame,p+_safe_motion(p,d,frame))
    _apply_tilt()
    _animate_thrust(dt,0.0,0.85 if drop_flare else 0.0)
    return 0
