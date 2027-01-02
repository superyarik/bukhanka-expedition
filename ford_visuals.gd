extends Node3D
## The look of the water at the two fords: one material per ford and profile, the same code for both.
## The meshes and what the wheels feel belong to the course (expedition_terrain.gd) and do not change here.
## The pond keeps its still water and gets no waves. --gfx-disable=water: there is no such node.
const GraphicsProfile = preload("res://graphics_profile.gd")
## `water_detail` of the profile chooses; loaded when needed, so that a phone never builds the other one.
const SIMPLE := "res://ford_water_simple.gdshader" # phones and browsers: opaque, no lights of its own
const FULL := "res://ford_water.gdshader" # PC
const ART := "res://art/water/" # baked by tools/bake_fords.gd
const WAVE := "res://wheel_waves.gdshader" # of both: the rings of the wheels on the water

## What the maps hold (tools/bake_fords.gd).
const MAP_SIZE := Vector2i(256,32)
const DRY := 0.1  # metres of dry ground at the bottom of the depth scale
const EDGE := 1.5 # metres from the edge of the water, the top of the edge scale
## U of both meshes grows downstream: the direction of each stream is chosen there, once.
## deep: metres of water at the top of the depth scale. speed: metres a second of the stream.
## phase: seconds that one ford is ahead, so that they do not move in step.
const FORDS := {
    &"mill":{"deep":0.5,"half_m":5.5,"speed":0.75,"phase":0.0,"shallow":Color("#6f6a4e"),"deep_tint":Color("#2c4a48")},
    &"stone":{"deep":2.0,"half_m":8.7,"speed":1.0,"phase":13.0,"shallow":Color("#8f8060"),"deep_tint":Color("#1f4450")},
}

## The waves of the wheels: rings at once on phones and in browsers, and on a PC. The oldest gives way.
const WAVES := 16
const WAVES_PC := 32
const WAVE_LIFE := 1.2   # seconds, LIFE of wheel_waves.gdshader
const WAVE_STEP := 0.45  # metres from ring to ring, more if the pool would not last: see push_contact
const WAVE_PAUSE := 0.08 # seconds from ring to ring of one wheel
const WAVE_FRESH := 0.6  # seconds: where a ring younger than this lies, another wheel leaves none
const WAVE_SEEN := 1.0   # seconds: a ring younger than this still shows and gives way to none
const WAVE_GAP := 0.3    # seconds: a wheel that is back sooner has only bounced and goes on
const WAVE_SLOW := 2.0   # metres a second: a slower wheel enters the water with a whole circle
const WAVE_DARK := 0.75  # green of `daylight`, half way into the night: below it the water of a phone gets no waves

var _bound := {} # id -> Ford
var _light := {} # the uniforms of the last set_light
var _dark := false
var _snow := 0.0
## Headlight and fog lamp of one side, if the game has a van: the beam of the first that shines is drawn
## on the water that takes no lights. The water shows one beam: with both on, the fog lamp adds nothing to it.
var beams: Array[SpotLight3D] = []

class Ford:
    var mesh: MeshInstance3D
    var length_m: float
    var speed: float     # of the stream
    var full: bool
    var beaming := false # its material shows a beam
    var box: AABB
    var banks := PackedVector2Array() # z of both banks at every cross section, upstream first

## The way of one wheel through the water.
class Track:
    var from := Vector3.INF  # where its last ring was left. INF: it enters and waits for its first one
    var leads := false       # by this wheel, not by one in front of it
    var pause := 0.0         # seconds until the next may come
    var seen := -INF         # when it last touched the water, on _time

var _waves := MultiMeshInstance3D.new()
var _tracks: Array[Track] = []        # of every wheel, by its number
var _leading := 0                     # how many of them leave rings
var _births := PackedFloat32Array()   # of every ring, on _clock
var _places := PackedVector3Array()   # where it was born
var _next := 0                        # the oldest ring, or a free one
var _clock := 0.0                     # seconds since there have been rings
var _last_birth := 0.0
var _time := 0.0                      # seconds, never set back

static func wanted() -> bool:
    return not GraphicsProfile.disabled("water")

func _init() -> void:
    for i in 8:
        _tracks.append(Track.new())
    var mesh := ArrayMesh.new()
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    # Half a ring on each side: x the side, y the way round it, z the rim or the inside. The shader lays
    # both out, so that they cover little more than the wave.
    arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1,0,1),Vector3(-1,0,0),Vector3(-1,0.5,1),Vector3(-1,1,0),Vector3(-1,1,1),
        Vector3(1,0,1),Vector3(1,0,0),Vector3(1,0.5,1),Vector3(1,1,0),Vector3(1,1,1)])
    arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2,1,2,3,2,3,4,5,6,7,6,7,8,7,8,9])
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    var material := ShaderMaterial.new()
    material.shader = load(WAVE)
    material.render_priority = -1 # after the clear water (see sorting_offset), before the glass of the van
    mesh.surface_set_material(0,material)
    var many := MultiMesh.new()
    many.transform_format = MultiMesh.TRANSFORM_3D
    many.mesh = mesh
    many.custom_aabb = AABB(Vector3(-900,-90,-750),Vector3(1800,390,1800)) # the map, as for the spray
    _waves.name = "WheelWaves"
    _waves.multimesh = many
    _waves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _waves.sorting_offset = 2000.0
    _waves.hide()
    add_child(_waves)

## What the water of a profile is made of.
static func files(profile: Dictionary) -> PackedStringArray:
    var list := PackedStringArray([FULL if profile.water_detail else SIMPLE,ART+"ripples.png"])
    for id: StringName in FORDS:
        list.append(ART+"%s.png" % id)
        if profile.water_detail:
            list.append(ART+"%s_flow.png" % id)
    return list

## Gives the water its material. Call it again with another profile to change the look: nothing of the
## former one stays. `shore`: the points of the mesh. Who builds the mesh gives them along: asking the graphics card for
## them waits, in a browser for all shaders that are being built.
func bind_ford(id: StringName,mesh: MeshInstance3D,length_m: float,profile: Dictionary,shore := PackedVector3Array()) -> void:
    var bound := Ford.new()
    bound.mesh = mesh
    bound.length_m = length_m
    bound.full = profile.get("water_detail",false)
    bound.box = mesh.get_aabb()
    bound.banks = _banks_of(shore if shore else mesh.mesh.get_faces())
    _bound[id] = bound
    var ford: Dictionary = FORDS[id]
    bound.speed = ford.speed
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
    clear_waves()
    _waves.multimesh.instance_count = WAVES_PC if bound.full else WAVES
    _births.resize(_waves.multimesh.instance_count)
    _places.resize(_waves.multimesh.instance_count)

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
    _dark = light.daylight.y < WAVE_DARK
    for id: StringName in _bound:
        for name: StringName in light:
            _bound[id].mesh.material_override.set_shader_parameter(name,light[name])
    for name: StringName in light:
        _wave_material().set_shader_parameter(name,light[name])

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

## A wheel stands or rolls in the water at p, which lies on its surface, with that velocity over the ground.
## wheel_wet_spray.gd tells it once a frame for every contact it has. A ring comes at once, the next after
## WAVE_STEP of way and WAVE_PAUSE. Nobody has to tell that a contact is lost: see WAVE_GAP.
## Only at the fords: on the pale water of the pond a wave would look like dirt.
## By night a wave on the water of a phone costs more than one sees of it.
func push_contact(wheel_id: int,p: Vector3,velocity: Vector3,dt: float) -> void:
    if _ford_at(p) == null or (_dark and _births.size() == WAVES):
        return
    var track := _tracks[wheel_id]
    if _time-track.seen > WAVE_GAP:
        track.from = Vector3.INF
    var enters := track.from == Vector3.INF
    track.seen = _time
    track.pause = 0.0 if enters else track.pause-dt
    # So far apart that no ring has to give way while it lives: then the wake is whole at any speed.
    var step := maxf(WAVE_STEP,velocity.length()*maxf(WAVE_PAUSE,WAVE_LIFE*_leading/_births.size()))
    if not enters and (track.pause > 0.0 or p.distance_squared_to(track.from) < step*step):
        return
    # A wheel that runs in the wake of another one leaves none and goes on from the ring it finds there.
    var near := _ring_near(p,velocity.normalized(),step*0.75,track.from)
    track.leads = near < 0
    _leading = 0
    for other in _tracks:
        _leading += int(other.leads and _time-other.seen <= WAVE_GAP)
    if near >= 0:
        track.from = _places[near]
    elif _next < _waves.multimesh.visible_instance_count and _clock-_births[_next] < WAVE_SEEN:
        return # the next frame asks again
    else:
        track.from = p
        _leave_ring(p,Vector3.ZERO if enters and velocity.length() < WAVE_SLOW else velocity)
    track.pause = WAVE_PAUSE

## For a new place of the van.
func clear_waves() -> void:
    for track in _tracks:
        track.seen = -INF
    _still_water()

func _still_water() -> void:
    _next = 0
    _clock = 0.0
    _waves.multimesh.visible_instance_count = 0
    _waves.hide()

## Once a frame, after the contacts.
func advance(dt: float) -> void:
    _time += dt
    if not _waves.visible:
        return
    _clock += dt
    if _clock-_last_birth < WAVE_LIFE:
        _wave_material().set_shader_parameter(&"now",_clock)
    else:
        _still_water()

func _wave_material() -> ShaderMaterial:
    return _waves.multimesh.mesh.surface_get_material(0)

## The nearest living ring on the track of a wheel, which goes `way`, but not the one at `own`. -1: none, or
## one that will soon be gone. What the other wheels leave in the same frame is no wake yet.
func _ring_near(p: Vector3,way: Vector3,reach: float,own: Vector3) -> int:
    var found := -1
    for i in _waves.multimesh.visible_instance_count:
        var age := _clock-_births[i]
        if _places[i] == own or age < 0.001 or age >= WAVE_LIFE: # _births is less exact than _clock
            continue
        var off := _places[i]-p
        var along := off.dot(way)
        if absf(along) < reach and (off-way*along).length_squared() < 0.25:
            reach = absf(along)
            found = i
    return found if found >= 0 and _clock-_births[found] < WAVE_FRESH else -1

func _leave_ring(p: Vector3,velocity: Vector3) -> void:
    var many := _waves.multimesh
    # No axes, the mesh is flat: numbers for the shader.
    var numbers := _river_at(p)
    numbers.x.x = _clock
    numbers.y = Vector3(velocity.x,velocity.z,0.0)
    many.set_instance_transform(_next,Transform3D(numbers,p))
    _births[_next] = _clock
    _places[_next] = p
    _last_birth = _clock
    many.visible_instance_count = maxi(many.visible_instance_count,_next+1)
    _next = (_next+1)%_births.size()
    _waves.show()

## null: p lies at neither ford.
func _ford_at(p: Vector3) -> Ford:
    for id: StringName in _bound:
        if _bound[id].box.grow(0.1).has_point(p):
            return _bound[id]
    return null

## The river at p, which lies at a ford. x: 0 and the metres from there to both banks. z: the way of the
## stream in x and z, and its metres a second.
func _river_at(p: Vector3) -> Basis:
    var ford := _ford_at(p)
    var sections := ford.banks.size()-1
    var at := clampf((p.x-ford.box.position.x)/ford.box.size.x,0.0,0.9999)*sections
    var from := ford.banks[int(at)]
    var to := ford.banks[int(at)+1]
    var way := Vector2(ford.box.size.x/sections,(to.x+to.y-from.x-from.y)*0.5).normalized()
    var here := from.lerp(to,at-int(at))
    return Basis(Vector3(0.0,p.z-here.x,here.y-p.z)*way.x,Vector3.ZERO,Vector3(way.x,way.y,ford.speed))

## z of both banks at every cross section of the drawn water: each lies on one x, at equal steps.
static func _banks_of(shore: PackedVector3Array) -> PackedVector2Array:
    var sections := {}
    for p in shore:
        var section: Vector2 = sections.get(p.x,Vector2(INF,-INF))
        sections[p.x] = Vector2(minf(section.x,p.z),maxf(section.y,p.z))
    sections.sort()
    return PackedVector2Array(sections.values())
