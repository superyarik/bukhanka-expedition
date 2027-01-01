extends Node3D
## The steam engine of the series Л at the station «Тихая», with its tender. x looks forward from the leading axle and
## y up from the rails. One mesh without textures is drawn near by and a coarse one from afar, so by day the engine is
## one draw call; the coarse one throws the shadow. Its lamps are a mesh of their own that is shown at night only: they
## glow and light nothing. The numbers are those of art/tools/build_steam_engine.py, which makes the model.
const MODEL = preload("res://art/steam_engine.glb")
const AXLES := [0.0,-2.87,-4.49,-6.15,-7.79,-9.75,-13.79,-15.84,-18.64,-20.69] # the leading, five driving, the tender
const COUPLERS := Vector2(1.50,-22.20)
const CHIMNEY := Vector3(-1.18,5.13,0.0) # the middle of its opening
const CHANGE_M := 70.0
const RAIL_TOP := 0.1625 # over the ground
const LAMPLIGHT := Color("#ffd690")
## What a vehicle runs into: the buffer beam, the running gear, the boiler, its casing, the cab, the tank of the
## tender, the coal. From the ground up, and nowhere wider or higher than what one sees.
const HULL := [
    AABB(Vector3(0.85,-RAIL_TOP,-0.90),Vector3(0.60,1.24+RAIL_TOP,1.80)),
    AABB(Vector3(-10.40,-RAIL_TOP,-1.51),Vector3(11.25,2.95+RAIL_TOP,3.02)),
    AABB(Vector3(-10.40,2.95,-1.03),Vector3(11.00,1.46,2.06)),
    AABB(Vector3(-5.53,4.41,-0.50),Vector3(4.75,0.57,1.00)),
    AABB(Vector3(-12.93,-RAIL_TOP,-1.55),Vector3(2.53,4.90+RAIL_TOP,3.10)),
    AABB(Vector3(-21.50,-RAIL_TOP,-1.55),Vector3(8.57,3.25+RAIL_TOP,3.10)),
    AABB(Vector3(-19.34,3.25,-1.55),Vector3(6.41,0.70,3.10)),
]
var glow: MeshInstance3D
var lamp: StandardMaterial3D

func _init() -> void:
    name = "SteamEngine"
    var model := MODEL.instantiate()
    var near := _take(model,"near")
    near.visibility_range_end = CHANGE_M
    var far := _take(model,"far")
    far.visibility_range_begin = CHANGE_M
    var shade := MeshInstance3D.new()
    shade.name = "shade"
    shade.mesh = far.mesh
    shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
    add_child(shade)
    glow = _take(model,"glow")
    model.free()
    # The same flags as the lamps of the van, so the same shader.
    lamp = StandardMaterial3D.new()
    lamp.albedo_color = LAMPLIGHT.darkened(0.45)
    lamp.roughness = 0.25
    lamp.emission_enabled = true
    lamp.emission = LAMPLIGHT
    glow.material_override = lamp
    shine(0.0)

func _take(model: Node, label: String) -> MeshInstance3D:
    var part: MeshInstance3D = model.get_node(label)
    model.remove_child(part)
    part.owner = null
    part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(part)
    return part

## `night` from 0 to 1.
func shine(night: float) -> void:
    glow.visible = night>0.2
    lamp.emission_energy_multiplier = 1.4*smoothstep(0.2,1.0,night)
