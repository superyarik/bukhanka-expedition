extends RefCounted
## Two things. What belongs to a phone whatever its graphics (`wanted`, `fit_device`), and what belongs to
## «Экономный» (`apply`): a PC has a way back from it (`restore`), a phone keeps it but for `fit_picture`.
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

const OUTDOORS := 2              # the visual layer of the course, which the lamp in the cabin leaves out on a phone
const MIRRORED := 0.75           # of the way from the top of the sky to its edge: the tone that a phone mirrors
const SEEN_AS := &"_seen_as"     # what is mounted on something larger has the size of that here

## True while the limits of `apply` are in force: on a PC with «Экономный», on a phone always. What the game puts
## down later asks for it.
static var light := false
static var stays := false  # on a phone: there is no way back, and nothing to remember
static var _swept := -1    # the frame in which freed props were last forgotten
static var _props := {}  # id of a prop -> its shadow, range and margin before `apply`
static var _others := {} # [id of a lamp, the sun, ..., property] -> its value before

## A phone, or the preview of one on a PC: the sort of device, not the choice of the graphics.
static func wanted() -> bool:
    return handheld() or "--mobile-quality" in OS.get_cmdline_user_args()

# A phone or a tablet. Its browser counts too: the web build has no "mobile" feature,
# so there the touch screen tells (an iPad's browser calls itself a desktop one)
static func handheld() -> bool:
    return OS.has_feature("mobile") or (OS.has_feature("web") and DisplayServer.is_touchscreen_available())

## Once, at the start of a phone. What is set here and in `apply` stays with any graphics. Another number of splits or
## a shadow of the headlamps would be another lit shader of everything in sight, and props seen from further away may
## have one that the phone has never drawn: each is more than two seconds of a still picture on a weak phone.
static func fit_device(game: Node3D) -> void:
    Engine.max_fps = MAX_FPS
    # The engine's own filter is hard on a phone.
    RenderingServer.directional_soft_shadow_filter_set_quality(SHADOW_FILTER)
    # The specular of bare earth under the headlights costs a fifth of a night frame. Lambert instead of Burley
    # gained nothing measurable and darkened the road. A PC keeps it: it would be one shader more at each switch.
    game.course.ground_material().specular_mode = BaseMaterial3D.SPECULAR_DISABLED
    # The lamp under the roof of the van has no shadow, so each strip of the ground and each batch of trees and boxes
    # around the van reckoned it at all its pixels, for a light that nobody sees there: 4.7 ms of 40 on a hot weak phone.
    for part: GeometryInstance3D in game.course.find_children("*","GeometryInstance3D",true,false):
        part.layers = OUTDOORS
    for lamp: OmniLight3D in game.car.find_children("CabinBounce","OmniLight3D",true,false):
        lamp.light_cull_mask &= ~OUTDOORS
    # The fog covers the whole sky, which was still reckoned at each pixel: 0.9 ms of 40 on a hot weak phone.
    for world: WorldEnvironment in game.find_children("*","WorldEnvironment",true,false):
        world.environment.background_mode = Environment.BG_COLOR
        _mirror_one_tone(game,world.environment)
    # The clear glass of the vans fills two fifths of the driver's picture, and the sun's shadow costs five samples in
    # each pixel of it. A PC keeps that with any graphics, for the same reason.
    for root: Node in [game.car,game.garage,game.mountain_fleet]:
        for part: MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
            for i in part.mesh.get_surface_count() if part.mesh!=null else 0:
                var glass := part.get_active_material(i) as StandardMaterial3D
                if glass!=null and glass.resource_name.begins_with("Clear glazing"):
                    glass.disable_receive_shadows = true
    apply(game)
    # One map for the whole reach of the sun's shadow. With two the shader reads both at every pixel, ten samples for
    # five, and the van is drawn into both: 4 to 5 ms of 40 on a hot weak phone. The edges are a little softer. Who has
    # chosen other graphics for his phone keeps two: one is too coarse for their reach.
    if game.graphics.profile.id==&"mobile":
        for sun: DirectionalLight3D in game.find_children("*","DirectionalLight3D",true,false):
            _put(sun,&"directional_shadow_mode",DirectionalLight3D.SHADOW_ORTHOGONAL)

## What shines mirrors one tone of the sky, and no pixel reads the picture of it: 1 ms of 36 on a hot weak phone.
static func _mirror_one_tone(game: Node3D, env: Environment) -> void:
    var paint := func() -> void:
        var sky := env.sky.sky_material as ProceduralSkyMaterial
        env.background_color = sky.sky_top_color.lerp(sky.sky_horizon_color,MIRRORED)
    paint.call()
    game.day_night.repainted.connect(paint)
    # The picture has to be there first: without it all shaders would be others, and the phone has made these.
    env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
    var tree := game.get_tree()
    await game.warmup.finished
    for i in 3: # a browser has drawn nothing yet
        await tree.process_frame
    env.reflected_light_source = Environment.REFLECTION_SOURCE_BG

## What a phone changes with the graphics too: the 3D scale, and the near split of the sun, which is a share of the
## whole reach of its shadow.
static func fit_picture(game: Node3D, scale: float, shadow_m: float) -> void:
    _put(game.get_viewport(),&"scaling_3d_mode",Viewport.SCALING_3D_MODE_BILINEAR)
    _put(game.get_viewport(),&"scaling_3d_scale",scale)
    for sun: DirectionalLight3D in game.find_children("*","DirectionalLight3D",true,false):
        _put(sun,&"directional_shadow_split_1",SUN_SHADOW_NEAR_SPLIT*SUN_SHADOW_DISTANCE/shadow_m)

## Brings the game to «Экономный» and remembers what was there. Safe to call again.
static func apply(game: Node3D) -> int:
    light = true
    fit_picture(game,SCALE_3D,SUN_SHADOW_DISTANCE)
    for s: Array in shader_settings(game,true):
        _put(s[0],s[1],s[2])
    for beam: SpotLight3D in game.lamps.beams+game.lamps.fog_beams:
        _put(beam,&"spot_range",minf(beam.spot_range,HEADLIGHT_REACH))
    _put(game.lamps,&"running_tail_pool",false)
    _put(game.lamps,&"beam_energy",_before(game.lamps,&"beam_energy")*HEADLIGHT_GAIN)
    _put(game,&"flight_far",FLIGHT_FAR)
    for small: Node in [game.plush,game.axles]:
        if is_instance_valid(small):
            for g: GeometryInstance3D in small.find_children("*","GeometryInstance3D",true,false):
                _no_shadow(g)
    return limit_far_props(game,kept_nodes(game))

## What of all this makes another shader of everything in sight, as [object, property, value]: of «Экономный», or
## of the graphics that come after it. With it go the 3D scale and the MSAA of the profile.
static func shader_settings(game: Node3D, economical: bool) -> Array:
    var list := []
    for sun: DirectionalLight3D in game.find_children("*","DirectionalLight3D",true,false):
        list.append([sun,&"directional_shadow_mode",DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if economical else _before(sun,&"directional_shadow_mode")])
    for beam: SpotLight3D in game.lamps.beams+game.lamps.fog_beams:
        list.append([beam,&"shadow_enabled",false if economical else _before(beam,&"shadow_enabled")])
    return list

## Gives everything back as it was before the first `apply`. Who had no shadow then gets none.
static func restore() -> void:
    light = false
    for id: int in _props:
        if is_instance_id_valid(id):
            var g := instance_from_id(id) as GeometryInstance3D
            g.cast_shadow = int(_props[id].x) as GeometryInstance3D.ShadowCastingSetting
            g.visibility_range_end = _props[id].y
            g.visibility_range_end_margin = _props[id].z
    for key: Array in _others:
        if is_instance_id_valid(key[0]):
            instance_from_id(key[0]).set(key[1],_others[key])
    _props = {}
    _others = {}

static func _before(what: Object, property: StringName) -> Variant:
    return _others.get([what.get_instance_id(),property],what.get(property))

static func _put(what: Object, property: StringName, value: Variant) -> void:
    _others[[what.get_instance_id(),property]] = _before(what,property)
    what.set(property,value)

static func _remember(g: GeometryInstance3D) -> void:
    if stays or _props.has(g.get_instance_id()):
        return
    if _swept != Engine.get_process_frames(): # piles of gifts come and go: once in a frame, what is gone is forgotten
        _swept = Engine.get_process_frames()
        for id: int in _props.keys():
            if not is_instance_id_valid(id):
                _props.erase(id)
    _props[g.get_instance_id()] = Vector3(g.cast_shadow,g.visibility_range_end,g.visibility_range_end_margin)

static func _no_shadow(g: GeometryInstance3D) -> void:
    if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
        _remember(g)
        g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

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
        if not _kept(node,keep):
            changed += int(limit(node))
    return changed

## The same for one prop that the game puts down while `light`. What is mounted on something larger goes out of
## sight with that, and its shadow lies in the shadow of that.
static func limit(g: GeometryInstance3D) -> bool:
    var size := extent(g)
    if size >= HUGE:
        return false
    if size < SMALL_PROP or g.has_meta(SEEN_AS):
        _no_shadow(g)
    if g.visibility_range_end <= 0.0:
        limit_range(g)
    return true

static func limit_range(g: GeometryInstance3D) -> void:
    _remember(g)
    g.visibility_range_end = maxf(50.0,30.0+float(g.get_meta(SEEN_AS,extent(g)))*20.0)
    g.visibility_range_end_margin = 5.0

## Average half-diagonal of the visible box in world metres.
static func extent(g: GeometryInstance3D) -> float:
    return g.get_aabb().size.length()*g.global_basis.get_scale().length()/sqrt(3.0)

static func _kept(node: Node, keep: Array[Node]) -> bool:
    for owner_node in keep:
        if is_instance_valid(owner_node) and (owner_node==node or owner_node.is_ancestor_of(node)):
            return true
    return false
