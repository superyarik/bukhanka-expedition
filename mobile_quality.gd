extends RefCounted
## Lighter rendering for phones. Desktop keeps full quality.
## Numbers come from measurements on the GL Compatibility renderer,
## see docs/performance-android.md.

const SCALE_3D := 0.7            # 2400×1080 screen -> about 1680×756 for 3D; HUD stays sharp
const MAX_FPS := 60              # 120 Hz phone screens otherwise double the GPU work and heat up
const SUN_SHADOW_DISTANCE := 35.0 # set by graphics_lighting.gd through the mobile profile
# Share of the shadow distance in the sharp near split: 12.25 m holds the van and its
# trailer at the default orbit zoom. Godot's default 0.1 (3.5 m) left them in the
# coarse far split, which made their shadows blocky in 0.25.4.
const SUN_SHADOW_NEAR_SPLIT := 0.35
# Mobile defaults to hard shadow edges; desktop's default PCF filter hides the stair steps.
const SHADOW_FILTER := RenderingServer.SHADOW_QUALITY_SOFT_LOW
const HEADLIGHT_REACH := 70.0
const HEADLIGHT_GAIN := 1.25     # keeps the lit road as bright as on a PC, whose ground has specular
const FLIGHT_FAR := 300.0        # instead of 560 m; ground camera keeps 140 m
const SMALL_PROP := 3.0          # metres: props below this cast no shadow
const HUGE := 60.0               # terrain strips, MultiMesh sectors, water keep drawing at any range

static func wanted() -> bool:
    return handheld() or "--mobile-quality" in OS.get_cmdline_user_args()

# A phone or a tablet. Its browser counts too: the web build has no "mobile" feature,
# so there the touch screen tells (an iPad's browser calls itself a desktop one)
static func handheld() -> bool:
    return OS.has_feature("mobile") or (OS.has_feature("web") and DisplayServer.is_touchscreen_available())

static func apply(game: Node3D) -> int:
    var viewport := game.get_viewport()
    viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
    viewport.scaling_3d_scale = SCALE_3D
    Engine.max_fps = MAX_FPS
    for sun: DirectionalLight3D in game.find_children("*","DirectionalLight3D",true,false):
        sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
        sun.directional_shadow_split_1 = SUN_SHADOW_NEAR_SPLIT
    RenderingServer.directional_soft_shadow_filter_set_quality(SHADOW_FILTER)
    for beam: SpotLight3D in game.lamps.beams:
        beam.shadow_enabled = false
        beam.spot_range = minf(beam.spot_range,HEADLIGHT_REACH)
    for beam: SpotLight3D in game.lamps.fog_beams:
        beam.shadow_enabled = false
        beam.spot_range = minf(beam.spot_range,HEADLIGHT_REACH)
    # The ground fills half the screen, and its specular under the headlights costs a fifth of a
    # night frame. Lambert instead of Burley gained nothing measurable and darkened the road.
    var ground: StandardMaterial3D = game.course.ground_material()
    ground.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
    # The clear glass of the vans fills two fifths of the driver's picture, and the shadow costs five samples a pixel.
    for root: Node in [game.car,game.garage,game.mountain_fleet]:
        for part: MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
            for i in part.mesh.get_surface_count() if part.mesh!=null else 0:
                var glass := part.get_active_material(i) as StandardMaterial3D
                if glass!=null and glass.resource_name.begins_with("Clear glazing"):
                    glass.disable_receive_shadows = true
    game.lamps.running_tail_pool = false
    game.lamps.beam_energy *= HEADLIGHT_GAIN
    game.flight_far = FLIGHT_FAR
    if is_instance_valid(game.plush):
        for g: GeometryInstance3D in game.plush.find_children("*","GeometryInstance3D",true,false):
            g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    return limit_far_props(game,kept_nodes(game))

## Never range-limited: the player's van, time-trial gates, the forest (a sector may be smaller than
## HUGE, but a tree must show as far as the camera sees), the undergrowth with ranges of its own, and effects that draw
## world-space meshes from a node at the origin (tyre tracks, snow ruts, spray, smoke).
## Their bounds grow while driving, so a fixed range would hide them.
static func kept_nodes(game: Node3D) -> Array[Node]:
    var keep: Array[Node] = [game.car]
    keep.append_array(game.gate_marks)
    for effect: Node in [game.grass_tracks,game.winter,game.mud_fx,game.wet_fx,game.course.fords,game.drift_smoke,game.vehicle_fx,game.flight,game.grime,game.course.get_node_or_null("Forest"),game.course.get_node_or_null("Undergrowth")]:
        if is_instance_valid(effect):
            keep.append(effect)
    return keep

## Small and medium props stop drawing past a distance that grows with their size;
## the smallest ones also stop casting shadows. Returns how many props changed.
static func limit_far_props(root: Node, keep: Array[Node]) -> int:
    var changed := 0
    for node in root.find_children("*","GeometryInstance3D",true,false):
        var g := node as GeometryInstance3D
        if _kept(g,keep):
            continue
        var size := extent(g)
        if size >= HUGE:
            continue
        if size < SMALL_PROP:
            g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if g.visibility_range_end <= 0.0:
            limit_range(g)
        changed += 1
    return changed

## Also for a prop that the game puts down after `apply`. What is mounted on something larger takes the `size` of that.
static func limit_range(g: GeometryInstance3D, size := 0.0) -> void:
    g.visibility_range_end = maxf(50.0,30.0+(size if size>0.0 else extent(g))*20.0)
    g.visibility_range_end_margin = 5.0

## Average half-diagonal of the visible box in world metres.
static func extent(g: GeometryInstance3D) -> float:
    return g.get_aabb().size.length()*g.global_basis.get_scale().length()/sqrt(3.0)

static func _kept(node: Node, keep: Array[Node]) -> bool:
    for owner_node in keep:
        if is_instance_valid(owner_node) and (owner_node==node or owner_node.is_ancestor_of(node)):
            return true
    return false
