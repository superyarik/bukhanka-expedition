extends RefCounted
## The one writer of SSAO, the engine's glow, the colour adjustments and how far the sun's shadow reaches.
## Fog, sky, ambient and sun light belong to day_night.gd; the 3D scale belongs to mobile_quality.gd.
const GraphicsProfile = preload("res://graphics_profile.gd")

## Safe to call again, also with another profile.
func apply(env: Environment, sun: DirectionalLight3D, profile: Dictionary) -> void:
    env.ssao_enabled = profile.ssao and not GraphicsProfile.disabled("ao")
    env.ssao_radius = GraphicsProfile.SSAO_RADIUS
    env.ssao_intensity = GraphicsProfile.SSAO_INTENSITY
    # Off everywhere: merely switched on it moves half the pixels of a night frame. See lamp_halos.gd.
    env.glow_enabled = false
    # Neutral and off until there is a reason to grade the picture.
    env.adjustment_enabled = false
    env.adjustment_brightness = 1.0
    env.adjustment_contrast = 1.0
    env.adjustment_saturation = 1.0
    sun.directional_shadow_max_distance = profile.shadow_m

## Shows the shade baked into the vertex colours of a van's body or side door (art/tools/bake_van_shade.py),
## or the plain paint. The materials belong to the imported file, so every van that uses it follows. Call it
## before a van's paint is copied. The colours of `cabin` are its paint and always stay.
static func shade_van(model: Node3D, on: bool) -> void:
    for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
        for i in part.mesh.get_surface_count():
            var material := part.mesh.surface_get_material(i) as StandardMaterial3D
            if material!=null and material.resource_name!="cabin" and (part.mesh as ArrayMesh).surface_get_format(i)&Mesh.ARRAY_FORMAT_COLOR:
                material.vertex_color_use_as_albedo = on
