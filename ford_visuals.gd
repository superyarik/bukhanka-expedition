extends Node3D
## The look of the water at the two fords: one material per ford and profile, the same code for both.
## The meshes and what the wheels feel belong to the course (expedition_terrain.gd) and do not change here.
## The pond stands still and has no part in this. --gfx-disable=water: there is no such node.
const GraphicsProfile = preload("res://graphics_profile.gd")
## `water_detail` of the profile chooses; loaded when needed, so that a phone never builds the other one.
const SIMPLE := "res://ford_water_simple.gdshader" # phones and browsers: opaque, no lights of its own
const FULL := "res://ford_water.gdshader" # PC
const ART := "res://art/water/" # baked by tools/bake_fords.gd

## What the maps hold (tools/bake_fords.gd).
const MAP_SIZE := Vector2i(256,32)
const DRY := 0.1  # metres of dry ground at the bottom of the depth scale
const EDGE := 1.5 # metres from the edge of the water, the top of the edge scale
## U of both meshes grows downstream: the direction of each stream is chosen there, once.
## deep: metres of water at the top of the depth scale. speed: metres a second of the stream.
## phase: seconds that one ford is ahead, so that they do not move in step.
const FORDS := {
    &"mill":{"deep":0.5,"half_m":3.4,"speed":0.75,"phase":0.0,"shallow":Color("#6f6a4e"),"deep_tint":Color("#2c4a48")},
    &"stone":{"deep":2.0,"half_m":7.3,"speed":1.0,"phase":13.0,"shallow":Color("#8f8060"),"deep_tint":Color("#1f4450")},
}

var _bound := {} # id -> Ford
var _light := {} # the uniforms of the last set_light
var _snow := 0.0
## Headlight and fog lamp of one side, if the game has a van: the beam of the first that shines is drawn
## on the water that takes no lights. The water shows one beam: with both on, the fog lamp adds nothing to it.
var beams: Array[SpotLight3D] = []

class Ford:
    var mesh: MeshInstance3D
    var length_m: float
    var full: bool
    var beaming := false # its material shows a beam

static func wanted() -> bool:
    return not GraphicsProfile.disabled("water")

## Gives the water its material. Call it again with another profile to change the look: nothing of the
## former one stays.
func bind_ford(id: StringName,mesh: MeshInstance3D,length_m: float,profile: Dictionary) -> void:
    var bound := Ford.new()
    bound.mesh = mesh
    bound.length_m = length_m
    bound.full = profile.get("water_detail",false)
    _bound[id] = bound
    var ford: Dictionary = FORDS[id]
    var material := ShaderMaterial.new()
    material.shader = load(FULL if bound.full else SIMPLE)
    material.set_shader_parameter("bed",load(ART+"%s.png" % id))
    material.set_shader_parameter("ripples",load(ART+"ripples.png"))
    if bound.full:
        material.set_shader_parameter("current",load(ART+"%s_flow.png" % id))
        material.set_shader_parameter("snow",_snow)
        material.render_priority = -1 # clear: drawn before the glass of the van, the spray and the foam
    material.set_shader_parameter("span",Vector2(length_m,2.0*ford.half_m))
    material.set_shader_parameter("depths",Vector2(ford.deep+DRY,-DRY))
    material.set_shader_parameter("speed",ford.speed)
    material.set_shader_parameter("phase",ford.phase)
    material.set_shader_parameter("shallow",ford.shallow)
    material.set_shader_parameter("deep",ford.deep_tint)
    for name: StringName in _light:
        material.set_shader_parameter(name,_light[name])
    mesh.material_override = material
    set_process(not bound.full)

func _process(_dt: float) -> void:
    var beam: SpotLight3D = null
    for lamp in beams:
        if beam == null and is_instance_valid(lamp) and lamp.visible:
            beam = lamp
    for id: StringName in _bound:
        var ford: Ford = _bound[id]
        # Most of a night the van is far from both fords: then nothing is handed over.
        var near := beam != null and ford.mesh.get_aabb().grow(beam.spot_range).has_point(beam.global_position)
        if near:
            _shine(ford.mesh.material_override,beam)
        elif ford.beaming:
            ford.mesh.material_override.set_shader_parameter(&"lamp_light",Vector3.ZERO)
        ford.beaming = near

func _shine(material: ShaderMaterial,beam: SpotLight3D) -> void:
    var light := beam.light_color.srgb_to_linear()*beam.light_energy*0.7
    var at := beam.global_position
    var way := -beam.global_basis.z
    material.set_shader_parameter(&"lamp_light",Vector3(light.r,light.g,light.b))
    material.set_shader_parameter(&"lamp_at",Vector4(at.x,at.y,at.z,1.0/beam.spot_range))
    material.set_shader_parameter(&"lamp_way",Vector4(way.x,way.y,way.z,cos(deg_to_rad(beam.spot_angle))))

## The light of the scene, for the water that has no lights: graphics_lighting.gd hands it over when it changes.
func set_light(light: Dictionary) -> void:
    _light = light
    for id: StringName in _bound:
        for name: StringName in light:
            _bound[id].mesh.material_override.set_shader_parameter(name,light[name])

## How much snow lies on the ground, and so on the bed, which only the clear water shows.
func set_snow(cover: float) -> void:
    if cover == _snow:
        return
    _snow = cover
    for id: StringName in _bound:
        if _bound[id].full:
            _bound[id].mesh.material_override.set_shader_parameter(&"snow",cover)

func mesh_of(id: StringName) -> MeshInstance3D:
    return _bound[id].mesh

func length_of(id: StringName) -> float:
    return _bound[id].length_m

## Metres along a line from its start to each of its points.
static func along(line: PackedVector2Array) -> PackedFloat32Array:
    var way := PackedFloat32Array([0.0])
    for i in range(1,line.size()):
        way.append(way[i-1]+line[i].distance_to(line[i-1]))
    return way
