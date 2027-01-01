extends SceneTree
## «Экономный», as a phone starts with it: lighter settings that keep the game playable. What a phone keeps with
## any graphics is asked too; the way back is in gfx_profiles.gd.
const MobileQuality = preload("res://mobile_quality.gd")
const GraphicsProfile = preload("res://graphics_profile.gd")
const GraphicsLighting = preload("res://graphics_lighting.gd")
const ShaderWarmup = preload("res://shader_warmup.gd")
const SharkBus = preload("res://shark_bus.gd")
const BusRoutes = preload("res://bus_routes.gd")
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func ranged(of: Node) -> Array:
    return of.find_children("*","GeometryInstance3D",true,false).filter(func(g: GeometryInstance3D) -> bool: return g.visibility_range_end>0.0)

## The materials of the vans' clear glass: the driven van, its side door, those in the garages, both 8x8: five at
## least.
func van_glass(game: Node3D) -> Dictionary:
    var found := {}
    for part: MeshInstance3D in game.find_children("*","MeshInstance3D",true,false):
        for i in part.mesh.get_surface_count() if part.mesh!=null else 0:
            var glass := part.get_active_material(i) as StandardMaterial3D
            if glass!=null and glass.resource_name.begins_with("Clear glazing"):
                found[glass] = game.get_path_to(part)
    return found

func shaders_of(materials: Dictionary) -> Dictionary:
    var shaders := {}
    for material: Material in materials:
        shaders[ShaderWarmup._shader_of(material)] = true
    return shaders

## What the lamp under the roof of the van may light in a branch of the scene.
func lit_by(lamp: Light3D, branch: Node) -> Array:
    return branch.find_children("*","GeometryInstance3D",true,false).filter(func(g: GeometryInstance3D) -> bool: return g.layers&lamp.light_cull_mask)

func _run() -> void:
    var game: Node3D = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    await ticks(120)
    var viewport := root.get_viewport()
    var env: Environment = (game.find_children("*","WorldEnvironment",true,false)[0] as WorldEnvironment).environment
    check(env.background_mode==Environment.BG_SKY,"desktop draws its sky")
    check(not MobileQuality.wanted() and is_equal_approx(viewport.scaling_3d_scale,1.0) and Engine.max_fps==0,
        "desktop keeps full 3D resolution and no FPS cap")
    var sun: DirectionalLight3D = game.find_children("*","DirectionalLight3D",true,false)[0]
    check(sun.directional_shadow_mode==DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS and is_equal_approx(sun.directional_shadow_max_distance,55.0),
        "desktop keeps the 4-split 55 m sun shadow")

    var signs: Node = game.bus.get_node("BusStops")
    check(signs.get_child_count()==BusRoutes.STOPS.size() and ranged(signs).is_empty(),"desktop: the bus signs are drawn at any distance")

    var ground: StandardMaterial3D = game.course.ground_material()
    check(ground.specular_mode==BaseMaterial3D.SPECULAR_SCHLICK_GGX and ground.diffuse_mode==BaseMaterial3D.DIFFUSE_BURLEY,
        "desktop keeps the ground specular")
    game.lamps.advance(1.0/120.0,1.0,false,false,0.0)
    check(is_equal_approx(game.lamps.beams[0].light_energy,13.5),"desktop headlights keep their energy")
    var panes := van_glass(game)
    check(panes.size()>=5 and panes.keys().all(func(glass: StandardMaterial3D) -> bool: return not glass.disable_receive_shadows),
        "desktop: the glass of the vans takes the sun's shadow: %d materials" % panes.size())
    var looks := shaders_of(panes)
    var lamp: OmniLight3D = game.car.find_child("CabinBounce",true,false)
    var outside: int = game.course.find_children("*","GeometryInstance3D",true,false).size()
    var inside: int = game.car.find_children("*","GeometryInstance3D",true,false).size()
    check(outside>500 and lit_by(lamp,game.course).size()==outside,"desktop: the lamp of the cabin reaches the ground as well")
    var changed := MobileQuality.apply(game)
    # As the game goes on: the owner of the lighting puts the phone's profile over its limits.
    GraphicsLighting.new().apply(env,sun,GraphicsProfile.resolve(&"mobile",true,false))
    check(not env.ssao_enabled and not env.glow_enabled,"phone: no SSAO, no glow")
    check(is_equal_approx(viewport.scaling_3d_scale,MobileQuality.SCALE_3D) and viewport.scaling_3d_mode==Viewport.SCALING_3D_MODE_BILINEAR,
        "phone renders 3D at 0.7 scale")
    # The sharp near split must hold the van and its trailer at the default orbit zoom
    # (7.9 m plus half the van, with margin), otherwise their shadows fall into the coarse far split.
    var farthest_van: float = game.ORBIT_DEFAULT_DISTANCE+2.3+1.5
    check(sun.directional_shadow_mode==DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS and sun.directional_shadow_split_1*sun.directional_shadow_max_distance>=farthest_van,
        "«Экономный» on a PC: 2 splits of the sun shadow, the near one covers the van and trailer: %.1f m >= %.1f m" % [sun.directional_shadow_split_1*sun.directional_shadow_max_distance,farthest_van])
    check(Engine.max_fps==0 and ground.specular_mode==BaseMaterial3D.SPECULAR_SCHLICK_GGX and panes.keys().all(func(glass: StandardMaterial3D) -> bool: return not glass.disable_receive_shadows),
        "«Экономный» on a PC does not bring the frame cap of a phone, nor another shader of the earth and of the glass")
    MobileQuality.fit_device(game) # its own graphics are «Сбалансированный»
    check(sun.directional_shadow_mode==DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,"a phone that starts with other graphics: 2 splits for their longer shadow")
    game.graphics.profile = GraphicsProfile.resolve(&"mobile",true,false)
    MobileQuality.fit_device(game)
    check(ground.specular_mode==BaseMaterial3D.SPECULAR_DISABLED and ground.diffuse_mode==BaseMaterial3D.DIFFUSE_BURLEY,
        "phone ground: no specular, the Burley diffuse stays")
    check(Engine.max_fps==60,"phone caps the frame rate at 60")
    check(lit_by(lamp,game.course).is_empty() and lit_by(lamp,game.car).size()==inside and inside>20,
        "phone: the lamp of the cabin lights the van and nothing of the world: %d and %d" % [lit_by(lamp,game.car).size(),lit_by(lamp,game.course).size()])
    var undergrowth: Node3D = game.course.get_node("Undergrowth")
    undergrowth.apply_profile(GraphicsProfile.resolve(&"balanced",true,false))
    check(lit_by(lamp,undergrowth).is_empty() and undergrowth.get_child_count()>0,"phone: nor the grass that other graphics plant")
    undergrowth.apply_profile(GraphicsProfile.resolve(&"mobile",true,false))
    for variant: int in [0,1,-1]: # the 8x8 that is driven is built at the first change to it
        game._set_eight_variant(variant)
        panes = van_glass(game)
        var lit := panes.keys().filter(func(glass: StandardMaterial3D) -> bool: return not glass.disable_receive_shadows)
        check(panes.size()>=5 and lit.is_empty(),"phone: no glass of a van takes a shadow, vehicle %d: %s" % [variant,lit.map(func(glass: StandardMaterial3D) -> String: return str(panes[glass]))])
    check(shaders_of(panes).size()==looks.size(),"phone: the glass has as many shaders as on a desktop: %d" % looks.size())
    check(sun.directional_shadow_mode==DirectionalLight3D.SHADOW_ORTHOGONAL and is_equal_approx(sun.directional_shadow_max_distance,35.0),
        "phone sun shadow: one map for all of its 35 m")
    GraphicsLighting.new().apply(env,sun,GraphicsProfile.resolve(&"ultra",true,false))
    check(is_equal_approx(sun.directional_shadow_max_distance,35.0),"and no more of them when it changes the graphics in the game")
    GraphicsLighting.new().apply(env,sun,GraphicsProfile.resolve(&"mobile",true,false))
    check(env.background_mode==Environment.BG_COLOR and env.ambient_light_source==Environment.AMBIENT_SOURCE_COLOR
        and env.fog_enabled and env.fog_sky_affect==1.0 and env.fog_aerial_perspective==0.0,"phone: the sky that the fog hides altogether is not reckoned")
    check(env.reflected_light_source==Environment.REFLECTION_SOURCE_SKY,"and is mirrored while the shaders are made")
    game.warmup.finished.emit()
    await ticks(20)
    var by_day := env.background_color
    check(env.reflected_light_source==Environment.REFLECTION_SOURCE_BG and by_day.get_luminance()>0.4,"then one tone of it is: %s" % by_day)
    game.day_night.toggle()
    await ticks(200)
    check(env.background_color.get_luminance()<by_day.get_luminance()*0.5,"which follows the light: %s at night" % env.background_color)
    game.day_night.toggle()
    await ticks(200)
    check(MobileQuality.SHADOW_FILTER==RenderingServer.SHADOW_QUALITY_SOFT_LOW,"phone shadows are filtered, not hard-edged")
    check(game.lamps.beams.size()>0 and game.lamps.beams.all(func(b: SpotLight3D) -> bool: return not b.shadow_enabled and b.spot_range<=70.0),
        "headlights cast no shadow and reach 70 m on phones")
    check(changed>1000,"far props limited: %d" % changed)
    game.lamps.advance(1.0/120.0,1.0,false,false,0.0)
    check(is_equal_approx(game.lamps.beams[0].light_energy,13.5*MobileQuality.HEADLIGHT_GAIN) and MobileQuality.HEADLIGHT_GAIN>1.0,
        "phone: brighter headlights make up for the ground without specular")
    check(not game.lamps.tail_pool.visible and game.lamps.beams[0].visible and game.lamps.energy("tail")>0.0,
        "phone: the tail lamps glow at night, but light no ground without the brake")
    game.lamps.advance(1.0/120.0,1.0,true,false,0.0)
    check(game.lamps.tail_pool.visible,"phone: braking still lights the ground behind")

    # The bus builds its signs after `apply`: a second bus in the same world.
    var bus: Node3D = SharkBus.new()
    game.add_child(bus)
    bus.setup(game.course,game.car,game.body_art,game.taxi.hinge,game.logbook,game.notices,false)
    for i in bus.BUILD_FRAME:
        bus.step(1.0/120.0,false,false)
    signs = bus.get_node("BusStops")
    var parts := signs.find_children("*","GeometryInstance3D",true,false)
    var reach: Array = parts.map(func(g: GeometryInstance3D) -> float: return g.visibility_range_end)
    check(signs.get_child_count()==BusRoutes.STOPS.size() and ranged(signs).size()==parts.size() and reach.max()<=150.0,
        "phone: all %d parts of the bus signs fade out, at %.0f…%.0f m" % [parts.size(),reach.min(),reach.max()])
    bus.queue_free()
    await ticks(1)

    var car_ranged := 0
    for g: GeometryInstance3D in game.car.find_children("*","GeometryInstance3D",true,false):
        car_ranged += int(g.visibility_range_end>0.0)
    check(car_ranged==0,"player's van never fades out")
    var gate_ranged := 0
    for gate: Node in game.gate_marks:
        for g: GeometryInstance3D in gate.find_children("*","GeometryInstance3D",true,false):
            gate_ranged += int(g.visibility_range_end>0.0)
    check(game.gate_marks.size()>0 and gate_ranged==0,"time-trial gates stay visible from afar")
    var effect_ranged := 0
    for effect: Node in [game.grass_tracks,game.winter,game.mud_fx,game.wet_fx,game.drift_smoke,game.vehicle_fx,game.flight,game.grime]:
        for g: GeometryInstance3D in effect.find_children("*","GeometryInstance3D",true,false):
            effect_ranged += int(g.visibility_range_end>0.0)
    check(effect_ranged==0,"tyre tracks, snow ruts, spray, dust and smoke are never range-limited")
    var huge_ranged := 0
    var small_casting := 0
    for g: GeometryInstance3D in game.find_children("*","GeometryInstance3D",true,false):
        if game.car.is_ancestor_of(g):
            continue
        var size := MobileQuality.extent(g)
        huge_ranged += int(size>=MobileQuality.HUGE and g.visibility_range_end>0.0)
        small_casting += int(size<MobileQuality.SMALL_PROP and g.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and not MobileQuality.kept_nodes(game).any(func(n: Node) -> bool: return n.is_ancestor_of(g)))
    check(huge_ranged==0,"terrain, water and MultiMesh sectors keep drawing at any range")
    check(small_casting==0,"props smaller than 3 m cast no shadow")

    await process_frame
    check(is_equal_approx(game.chase.far,140.0),"ground camera far plane unchanged")
    game.flight.start()
    await ticks(30)
    await process_frame
    check(game.flight.active and is_equal_approx(game.chase.far,MobileQuality.FLIGHT_FAR),"flight camera far plane is 300 m on phones")
    game.flight.stop()
    game.reset_vehicle()
    await ticks(120)
    var begin: Vector3 = game.car.global_position
    check(game.car.get_wheel_contact_count()==4,"van stands on four wheels")
    Input.action_press("Throttle")
    await ticks(360)
    Input.action_release("Throttle")
    check(game.car.global_position.distance_to(begin)>2.0,"van still drives with the phone profile")
    print("MOBILE_QUALITY failures=",failures)
    quit(1 if failures else 0)
