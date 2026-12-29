extends RefCounted
## The one writer of SSAO, glow, the colour adjustments and how far the sun's shadow reaches.
## Fog, sky, ambient and sun light belong to day_night.gd; the 3D scale belongs to mobile_quality.gd.
const GraphicsProfile = preload("res://graphics_profile.gd")

## Safe to call again, also with another profile.
func apply(env: Environment, sun: DirectionalLight3D, profile: Dictionary) -> void:
    env.ssao_enabled = profile.ssao and not GraphicsProfile.disabled("ao")
    env.ssao_radius = GraphicsProfile.SSAO_RADIUS
    env.ssao_intensity = GraphicsProfile.SSAO_INTENSITY
    env.glow_enabled = profile.glow and not GraphicsProfile.disabled("glow")
    env.glow_intensity = GraphicsProfile.GLOW_INTENSITY
    env.glow_bloom = GraphicsProfile.GLOW_BLOOM
    # Neutral and off until there is a reason to grade the picture.
    env.adjustment_enabled = false
    env.adjustment_brightness = 1.0
    env.adjustment_contrast = 1.0
    env.adjustment_saturation = 1.0
    sun.directional_shadow_max_distance = profile.shadow_m
