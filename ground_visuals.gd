extends RefCounted
## The materials of the ground meshes, one per profile. Props, the mill stream and the flat things
## beside the road keep the terrain's own material; --gfx-disable=ground keeps the ground on it too.
const PHONE = preload("res://ground_surface.gdshader")
const FULL = preload("res://ground_surface_full.gdshader")
const ART := "res://art/ground/" # painted by art/tools/build_ground.py

var _materials := {} # profile id -> ShaderMaterial

func material_for(profile: Dictionary) -> Material:
    if not _materials.has(profile.id):
        # Loaded here, not preloaded: a phone never loads the maps of the PC.
        var material := ShaderMaterial.new()
        material.shader = FULL if profile.ground_detail else PHONE
        material.set_shader_parameter("maps",load(ART+("ground_1024.png" if profile.ground_detail else "ground_512.png")))
        if profile.ground_detail:
            material.set_shader_parameter("relief",load(ART+"ground_normal_1024.png"))
        _materials[profile.id] = material
    return _materials[profile.id]

## How much snow lies, 0..1. The shaders do not read it yet: winter_weather.gd still covers the
## ground with its own material.
func set_snow(amount: float) -> void:
    for material: ShaderMaterial in _materials.values():
        material.set_shader_parameter("snow_cover",amount)
