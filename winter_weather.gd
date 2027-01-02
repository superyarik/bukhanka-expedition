extends Node3D
## Cosmetic weather: no changes to terrain collision, traction or camera distances.
const Tracks = preload("res://grass_tracks.gd")
const GroundVisuals = preload("res://ground_visuals.gd")
const GROUND = preload("res://winter_ground.gdshader")
const STOCK_WIPERS = preload("res://art/van_wipers.glb")
const WIPER_SWEEP := 0.71
var enabled := false
var cover := 0.0
var haze := 0.0
var snow: CPUParticles3D
var tracks: Tracks
var wiper_rigs: Array[Node3D] = []
var wiper_rest: Array[Basis] = []
var layers: Array[MeshInstance3D] = []
var snow_mat: ShaderMaterial # covers the ground that is not dressed (--gfx-disable=ground)
var ground_visuals: GroundVisuals
var forest: Node3D # its trees show the snow in their own material
var undergrowth: Node3D # the same, until the snow lies over it
var fords: Node3D # their water hides the snow on the bed
var summit: Node3D # its far body has a material of its own
var phase := 0.0
var sweep := 0.0
var surface_active := false

func setup(course: Node3D, car: Vehicle, body: Node3D, camera: Camera3D, visuals: GroundVisuals) -> void:
    ground_visuals = visuals
    forest = course.get_node_or_null("Forest")
    undergrowth = course.get_node_or_null("Undergrowth")
    fords = course.get_node_or_null("Fords")
    summit = course.get_node_or_null("Summit")
    snow_mat = ShaderMaterial.new()
    snow_mat.shader = GROUND
    for part in course.get_children():
        if part is StaticBody3D and part.has_meta("winter_ground"):
            for surface in part.get_children():
                if surface is MeshInstance3D:
                    layers.append(surface)
    tracks = Tracks.new()
    tracks.name = "SnowWheelRuts"
    tracks.snow_mode = true
    add_child(tracks)
    tracks.setup(car,course)
    _make_snow(camera)
    if is_instance_valid(body):
        _make_wipers(body)

func _make_snow(camera: Camera3D) -> void:
    snow = CPUParticles3D.new()
    snow.name = "WindblownFlakes"
    snow.emitting = false
    snow.amount = 1400
    snow.lifetime = 2.1
    snow.preprocess = 0.7
    snow.local_coords = false
    snow.direction = Vector3(0.82,-0.46,0.27).normalized()
    snow.spread = 27.0
    snow.gravity = Vector3(1.2,-2.5,0.4)
    snow.initial_velocity_min = 4.0
    snow.initial_velocity_max = 10.2
    snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
    snow.emission_box_extents = Vector3(10.0,4.0,12.0)
    snow.scale_amount_min = 0.25
    snow.scale_amount_max = 1.0
    var flake := QuadMesh.new()
    flake.size = Vector2(0.048,0.062)
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.92,0.97,1.0,0.77)
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
    mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    # Soft edges without depending on imported textures or compute shaders.
    var tex := GradientTexture2D.new()
    tex.width = 32
    tex.height = 32
    tex.fill = GradientTexture2D.FILL_RADIAL
    tex.fill_from = Vector2(0.5,0.5)
    tex.fill_to = Vector2(0.98,0.5)
    var gradient := Gradient.new()
    gradient.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0)])
    tex.gradient = gradient
    mat.albedo_texture = tex
    flake.material = mat
    snow.mesh = flake
    snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    camera.add_child(snow)
    snow.position = Vector3(-3.1,4.0,-11.0)

func _make_wipers(body: Node3D) -> void:
    add_wipers(body,Transform3D.IDENTITY)

## Connects the wiper pair of `skin` to the blizzard sweep. The 8×8 shells carry their own pair
## at the base of the glass (see `EightArt.wiper_mount`); a skin without one gets the factory rig at `mount`.
func add_wipers(skin: Node3D, mount: Transform3D) -> void:
    var left := skin.find_child("StockWiperLeft",true,false) as Node3D
    var right := skin.find_child("StockWiperRight",true,false) as Node3D
    if left == null or right == null:
        var rig := STOCK_WIPERS.instantiate() as Node3D
        rig.name = "StockWindshieldWipers"
        rig.transform = mount
        skin.add_child(rig)
        left = rig.find_child("StockWiperLeft",true,false) as Node3D
        right = rig.find_child("StockWiperRight",true,false) as Node3D
    assert(left != null and right != null, "Missing factory wiper pivots")
    for pivot in [left,right]:
        wiper_rigs.append(pivot)
        wiper_rest.append(pivot.basis)

func _draw_wipers() -> void:
    for i in wiper_rigs.size():
        # Both lower outer pivots sweep inwards and upwards on the plane of the glass.
        var side := 1.0 if wiper_rigs[i].name == &"StockWiperLeft" else -1.0
        wiper_rigs[i].basis = wiper_rest[i] * Basis(Vector3.BACK,side*WIPER_SWEEP*sweep)

func parked() -> bool:
    return is_zero_approx(sweep)

func ground_material_override_count() -> int:
    var count := 0
    for mesh in layers:
        count += int(mesh.material_override == snow_mat)
    return count

func toggle() -> void:
    enabled = not enabled
    snow.emitting = enabled
    if enabled and not surface_active:
        for mesh in layers:
            # A dressed mesh shows the snow in its own material: its override stays untouched.
            if not ground_visuals.owns(mesh.mesh.surface_get_material(0)):
                mesh.material_override = snow_mat
        surface_active = true
    tracks.cut_paths()

func advance(dt: float, airborne: bool) -> void:
    if not enabled and cover == 0.0 and haze == 0.0 and parked() and not surface_active:
        return
    cover = move_toward(cover,1.0 if enabled else 0.0,dt*(0.050 if enabled else 1.1))
    haze = move_toward(haze,1.0 if enabled else 0.0,dt*0.93)
    if surface_active:
        snow_mat.set_shader_parameter("snow_cover",cover)
        ground_visuals.set_snow(cover)
        if forest != null:
            forest.set_snow(cover)
        if undergrowth != null:
            undergrowth.set_snow(cover)
        if fords != null:
            fords.set_snow(cover)
        if summit != null:
            summit.set_snow(cover)
        tracks.snow_cover = cover
        tracks.mat.albedo_color.a = smoothstep(0.12,0.37,cover)
        if not enabled and cover == 0.0:
            for mesh in layers:
                if mesh.material_override == snow_mat:
                    mesh.material_override = null
            surface_active = false
            tracks.clear_all()
    if enabled:
        phase = fposmod(phase + dt * 0.93,1.0)
        sweep = 0.5 - 0.5 * cos(TAU * clampf(phase/0.93,0.0,1.0))
        if not airborne and cover >= 0.19:
            tracks.sample_wheels(dt)
        else:
            tracks.cut_paths()
    else:
        sweep = move_toward(sweep,0.0,dt*2.7)
        phase = 0.0
    _draw_wipers()
