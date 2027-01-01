extends RefCounted
## The materials of the ground meshes, one per profile. Props, the mill stream and the flat things
## beside the road keep the terrain's own material; --gfx-disable=ground keeps the ground on it too.
const PHONE = preload("res://ground_surface.gdshader")
const FULL = preload("res://ground_surface_full.gdshader")
const ART := "res://art/ground/" # painted by art/tools/build_ground.py

var _materials := {} # [profile id, ground_detail] -> ShaderMaterial
var _snow := 0.0
var _fog_tone := Vector4.ZERO # of the scene, as the shader of the phone wants it
var _fog_low := Vector2.ZERO

## The pictures of a profile. The two of 1024 are in the packages of a PC only.
static func files(profile: Dictionary) -> PackedStringArray:
    return [ART+"ground_1024.png",ART+"ground_normal_1024.png"] if profile.ground_detail else [ART+"ground_512.png"]

func material_for(profile: Dictionary) -> Material:
    var key := [profile.id,profile.ground_detail]
    if not _materials.has(key):
        # Loaded here, not preloaded: a phone never loads the maps of the PC.
        var material := ShaderMaterial.new()
        material.shader = FULL if profile.ground_detail else PHONE
        var maps := files(profile)
        material.set_shader_parameter("maps",load(maps[0]))
        if profile.ground_detail:
            material.set_shader_parameter("relief",load(maps[1]))
        material.set_shader_parameter("snow_cover",_snow)
        _materials[key] = material
        _take_fog(material)
    return _materials[key]

## Lets go of the materials of all other profiles, and of their pictures.
func keep_only(profile: Dictionary) -> void:
    var key := [profile.id,profile.ground_detail]
    _materials = {key:_materials[key]}

## True for the materials made here: they draw the snow themselves.
func owns(material: Material) -> bool:
    return material in _materials.values()

## How much snow lies, 0..1: in every material made so far and in any made later.
func set_snow(amount: float) -> void:
    _snow = amount
    for material: ShaderMaterial in _materials.values():
        material.set_shader_parameter("snow_cover",amount)

## The fog of the scene. The ground of a phone lays it over itself, see its shader. Called when day_night.gd or
## atmosphere_fx.gd has written another one, not every frame.
func set_fog(env: Environment) -> void:
    var tone := env.fog_light_color.srgb_to_linear()*env.fog_light_energy
    _fog_tone = Vector4(tone.r,tone.g,tone.b,env.fog_density if env.fog_enabled else 0.0)
    _fog_low = Vector2(env.fog_height,env.fog_height_density if env.fog_enabled else 0.0)
    for material: ShaderMaterial in _materials.values():
        _take_fog(material)

func _take_fog(material: ShaderMaterial) -> void:
    if material.shader==PHONE:
        material.set_shader_parameter("fog_tone",_fog_tone)
        material.set_shader_parameter("fog_low",_fog_low)
