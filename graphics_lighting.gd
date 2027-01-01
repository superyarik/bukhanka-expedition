extends RefCounted
## The one writer of SSAO, the engine's glow, the colour adjustments and how far the sun's shadow reaches.
## Fog, sky, ambient and sun light belong to day_night.gd; the 3D scale belongs to mobile_quality.gd.
const GraphicsProfile = preload("res://graphics_profile.gd")
const MobileQuality = preload("res://mobile_quality.gd")

## Safe to call again, also with another profile.
func apply(env: Environment, sun: DirectionalLight3D, profile: Dictionary) -> void:
    env.ssao_enabled = profile.ssao and not GraphicsProfile.disabled("ao")
    env.ssao_radius = GraphicsProfile.SSAO_RADIUS
    env.ssao_intensity = GraphicsProfile.SSAO_INTENSITY
    # Off everywhere: merely switched on it moves half the pixels of a night frame. See lamp_halos.gd.
    env.glow_enabled = false
    # Neutral: nothing grades the picture yet. On a phone with more than «Экономный» they are on for another reason:
    # they keep the tone curve out of the shaders, as the lower 3D scale does. Without them all shaders are others
    # with the whole resolution, and a switch stands still while a weak phone makes them.
    env.adjustment_enabled = profile.in_post
    env.adjustment_brightness = 1.0
    env.adjustment_contrast = 1.0
    env.adjustment_saturation = 1.0
    # A phone that has started with «Экономный» keeps its one map until it starts again: see fit_device of mobile_quality.gd.
    # With a longer reach that map would lose the small shadows on the van and let light into its cabin.
    sun.directional_shadow_max_distance = MobileQuality.SUN_SHADOW_DISTANCE if sun.directional_shadow_mode==DirectionalLight3D.SHADOW_ORTHOGONAL else float(profile.shadow_m)

## The light of the scene for the water of the fords: on a phone it has no lights of its own. Called when
## day_night.gd has painted another light, not every frame.
static func light_fords(fords: Node3D, env: Environment, sun: DirectionalLight3D) -> void:
    var sky := env.sky.sky_material as ProceduralSkyMaterial
    var to_sun := sun.global_basis.z
    var beam := sun.light_color.srgb_to_linear()*sun.light_energy
    fords.set_light({&"daylight":daylight(env,sun),&"sun_light":Vector3(beam.r,beam.g,beam.b),&"sun_way":to_sun,
        # The fog lies over the sky: what the water mirrors low over the banks is the fog.
        &"sky_low":env.fog_light_color,&"sky_high":sky.sky_top_color.lerp(sky.sky_horizon_color,0.3)})

## The light that falls on level ground, for shaders that take none. They multiply colours in sRGB, as
## GL Compatibility wants its ALBEDO: a linear level would make the night black.
static func daylight(env: Environment, sun: DirectionalLight3D) -> Vector3:
    var level := env.ambient_light_color.srgb_to_linear()*env.ambient_light_energy+sun.light_color.srgb_to_linear()*sun.light_energy*maxf(sun.global_basis.z.y,0.0)
    level = level.linear_to_srgb()
    return Vector3(level.r,level.g,level.b)

## Shows the shade baked into the van body's vertex colours (art/tools/bake_van_shade.py), or the
## plain paint. The materials belong to the imported body, so every van that uses it follows, and with them go the
## copies that this body wears: its paint, its lamps, the surfaces under the mud. The colours of `cabin` are its
## paint and always stay.
static func shade_van(body: Node3D, on: bool) -> void:
    for part: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
        var mesh := part.mesh as ArrayMesh
        for i in mesh.get_surface_count() if mesh!=null else 0: # a part made by code has none
            var material := mesh.surface_get_material(i) as StandardMaterial3D
            if material!=null and material.resource_name!="cabin" and mesh.surface_get_format(i)&Mesh.ARRAY_FORMAT_COLOR:
                material.vertex_color_use_as_albedo = on
                var worn := part.get_surface_override_material(i) as StandardMaterial3D
                if worn!=null:
                    worn.vertex_color_use_as_albedo = on
