extends Node3D
## The light of the headlamps and the front fog lamps as the air shows it: a soft cone before each lamp that burns,
## faint on a clear night, stronger and longer in a blizzard and in the haze of the mill. A PC only ("beams" of graphics_profile.gd): a
## phone and a browser have no such node. A beam lights nothing. The lamps stay the owners of when and where: this
## node rides on them, so it turns with the car and with the van that banks in flight. --gfx-disable=beams.
const GraphicsProfile = preload("res://graphics_profile.gd")
const ShaderWarmup = preload("res://shader_warmup.gd")
const SHADER := "res://light_beam.gdshader" # loaded when needed: a phone never has it

## spread: half the width and half the height for each metre, on a clear night and in a blizzard, where the flakes show
## the light beside the beam too. lens: metres from the point of the cone to the glass.
## reach: metres to the end on a clear night and in a blizzard.
const KINDS := {
    "head":{"spread":[Vector2(0.25,0.12),Vector2(0.30,0.24)],"lens":0.36,"reach":Vector2(9.0,14.0)},
    "fog":{"spread":[Vector2(0.80,0.14),Vector2(0.90,0.20)],"lens":0.10,"reach":Vector2(4.5,7.0)},
}
const SIDES := 16              # of the mesh of a cone
const CLEAR := 0.50            # strength on a clear night
const BLIZZARD := 1.25         # and in a blizzard at night
const SNOWY_DAY := 0.60        # and by day: on a clear day there is none
const LOOK := 0.1              # seconds between two rays of a pair
const BEHIND := 1.2            # metres behind the glass where a ray starts, or it would begin in a wall at the nose
const SHORTEST := 0.4          # metres; a shorter beam is not drawn
const ROOF := Vector2(2.0,25.0) # metres ahead of the glass and up, where a roof is looked for
const OPENING := 2.5           # shares a second: how fast the snow comes and goes at a roof
const ALONG := Vector2(0.35,0.2) # sine of the angle to the beam below which it fades: on a clear night, in a blizzard
const SLANT := Vector2(0.3,0.9) # in a blizzard only an eye beyond the first has more than SLANTED, beyond the second all
const SLANTED := 0.4           # about what a clear night has: a longer look through thick air burns a white spot
const LEAST := Vector2(0.11,0.4) # a smaller share than the first is none: no cone is drawn over the glass of the cabin
const SHRINK := 14.0           # shares a second: a beam draws in faster than it grows
const GROW := 5.0
const WORLD := 1|4             # layers of what stops the light: the world and the trailers, not the car (2)
const NO_GROUND := 50.0

var lamps: Node3D              # vehicle_lamps.gd
var car: Vehicle
var rig: Node3D                # trailer_rig.gd
var env: Environment
var pairs := {}                # kind -> Pair
var ground := 0.6              # metres from the car's origin down to what it stands on
var open_sky := -1.0           # 0 under a roof, where no snow falls; -1 is not known
var casts := 0                 # rays so far, for the test
var _roofed := false
var _wait := 0.0               # seconds to the next rays

class Pair:
    var nodes: Array[MeshInstance3D] = []
    var sources: Array[SpotLight3D] = []
    var material := ShaderMaterial.new()
    var strength := 0.0        # as drawn
    var free := INF            # metres to what stands in the way
    var length := 0.0
    var lit := false

static func wanted(profile: Dictionary) -> bool:
    return profile.beams and not GraphicsProfile.disabled("beams")

## After the lamps are there: this node becomes a child of them.
func setup(van_lamps: Node3D, vehicle: Vehicle, trailer_rig: Node3D, world: Environment) -> void:
    lamps = van_lamps
    car = vehicle
    rig = trailer_rig
    env = world
    lamps.add_child(self)
    var cone := _cone()
    for id: String in KINDS:
        var kind: Dictionary = KINDS[id]
        var pair := Pair.new()
        pair.sources.assign(lamps.beams if id=="head" else lamps.fog_beams)
        pair.material.shader = load(SHADER)
        pair.material.set_shader_parameter(&"tint",pair.sources[0].light_color)
        pair.material.set_shader_parameter(&"lens",kind.lens)
        var end: float = kind.lens+kind.reach.y
        var half := Vector3(kind.spread[1].x*end,kind.spread[1].y*end,kind.reach.y*0.5)*1.05
        for i in pair.sources.size():
            var node := MeshInstance3D.new()
            node.name = "Beam_%s%d" % [id,i]
            node.mesh = cone
            node.material_override = pair.material
            node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            node.custom_aabb = AABB(Vector3(0,0,-kind.reach.y*0.5)-half,half*2.0) # the shader makes its size
            node.visible = false
            add_child(node)
            pair.nodes.append(node)
        pairs[id] = pair
    ShaderWarmup.draw_once(self,pairs.head.material,cone)

## Round the axis -Z, one metre wide at each metre: the shader gives it its width and its length.
static func _cone() -> ArrayMesh:
    var points := PackedVector3Array()
    var indices := PackedInt32Array()
    var out := 1.0/cos(PI/SIDES) # the round beam lies inside the edges
    for end: float in [0.0,1.0]:
        for i in SIDES:
            var a := TAU*i/SIDES
            points.append(Vector3(cos(a)*out,sin(a)*out,end))
    for i in SIDES:
        var k := (i+1)%SIDES
        indices.append_array([i,k,SIDES+i,k,SIDES+k,SIDES+i])
        if i>0 and i<SIDES-1:
            indices.append_array([0,i+1,i,SIDES,SIDES+i,SIDES+i+1])
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = points
    arrays[Mesh.ARRAY_INDEX] = indices
    var made := ArrayMesh.new()
    made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return made

## The van has been put somewhere else: nothing of the old place counts.
func reset() -> void:
    for id: String in pairs:
        pairs[id].lit = false
    open_sky = -1.0

## Each picture, after the lamps and the camera. `night` and `snow` are the values of day_night.gd and winter_weather.gd
## after the interpolation, `eye` is where the camera is.
func update(dt: float, night: float, snow: float, eye: Vector3) -> void:
    _wait -= dt
    var tick := _wait<=0.0
    if tick:
        _wait = LOOK
    var on := []
    for id: String in pairs:
        var pair: Pair = pairs[id]
        # In flight the fog lamps cast no light: see vehicle_lamps.gd.
        if full(night,snow)<=0.0 or not (lamps.headlights_on if id=="head" else lamps.fog_on and not lamps.airborne):
            pair.lit = false
            _show(pair,0.0)
            continue
        if tick or not pair.lit:
            _look(pair)
        on.append(id)
    if snow>0.0 and not on.is_empty():
        snow *= _sky(dt,tick,pairs[on[0]])
    else: # nobody looks up: a roof may come before the lamps burn or the snow falls again
        open_sky = -1.0
    for id: String in on:
        var pair: Pair = pairs[id]
        var longest := reach(id,snow)
        var target := minf(longest,pair.free)
        if pair.lit:
            pair.length = lerpf(pair.length,target,1.0-exp(-(SHRINK if target<pair.length else GROW)*dt))
        else: # just switched on: it is as long as it can be
            pair.length = target
        pair.lit = true
        _show(pair,full(night,snow)*seen_from(id,eye,snow) if pair.length>SHORTEST else 0.0)
        if pair.strength>0.0:
            _pose(pair,spread(id,snow),longest)

func _show(pair: Pair, strength: float) -> void:
    if strength==pair.strength: # not "nearly": next to nothing would stay drawn by day
        return
    pair.strength = strength
    pair.material.set_shader_parameter(&"strength",strength)
    for node in pair.nodes:
        node.visible = strength>0.0

func _pose(pair: Pair, width: Vector2, longest: float) -> void:
    for i in pair.nodes.size():
        pair.nodes[i].transform = pair.sources[i].transform
    var tilt := pair.sources[0].rotation.x # both of a pair look down by the same angle
    pair.material.set_shader_parameter(&"reach",pair.length)
    pair.material.set_shader_parameter(&"fade",longest)
    pair.material.set_shader_parameter(&"spread",width)
    pair.material.set_shader_parameter(&"ground",Vector3(cos(tilt),-sin(tilt),pair.sources[0].position.y+ground))
    pair.material.set_shader_parameter(&"fog",env.fog_density)

## How much of the snow falls on the beams: a ray upwards, from the air that shows the most of them, looks for a roof.
func _sky(dt: float, tick: bool, pair: Pair) -> float:
    if tick or open_sky<0.0:
        var from := lamps.to_global(_middle(pair)+Vector3(0,0,-minf(ROOF.x,0.5*pair.free)))
        _roofed = not _ray(from,from+Vector3.UP*ROOF.y).is_empty()
    var goal := 0.0 if _roofed else 1.0
    open_sky = goal if open_sky<0.0 else move_toward(open_sky,goal,OPENING*dt)
    return open_sky

## One ray for both lamps, level with the car: a beam looks down a little, and the road is no obstacle.
func _look(pair: Pair) -> void:
    var from := _middle(pair)+Vector3(0,0,BEHIND)
    var hit := _ray(lamps.to_global(from),lamps.to_global(from+Vector3(0,0,-BEHIND-KINDS.head.reach.y)))
    pair.free = INF if hit.is_empty() else maxf(from.z-lamps.to_local(hit.position).z-BEHIND,0.0)
    _find_ground()

func _ray(from: Vector3, to: Vector3) -> Dictionary:
    var query := PhysicsRayQueryParameters3D.create(from,to,WORLD)
    if is_instance_valid(rig.attached): # it follows the car
        query.exclude = [rig.attached.get_rid()]
    casts += 1
    return get_world_3d().direct_space_state.intersect_ray(query)

## The wheels know it already.
func _find_ground() -> void:
    if lamps.airborne:
        ground = NO_GROUND
        return
    var sum := 0.0
    var standing := 0
    for wheel: Wheel in car.wheel_array:
        if wheel.position.z<0.0 and wheel.is_colliding():
            sum -= lamps.to_local(wheel.get_collision_point()).y
            standing += 1
    # In a jump on the wheels the road falls away from under the beam.
    ground = sum/standing if standing>0 else minf(ground+0.15,NO_GROUND)

static func _middle(pair: Pair) -> Vector3:
    return (pair.sources[0].position+pair.sources[1].position)*0.5

## How thick the air is, 0..1: the snow, or the height fog when the lamps are in it. That fog lies at the mill only: in the
## patches over the other waters (atmosphere_fx.gd) a beam is as in clear air.
func _thickness(snow: float) -> float:
    var deep := clampf(env.fog_height+0.5-lamps.global_position.y,0.0,1.0)
    return maxf(snow,deep*clampf(env.fog_height_density*2.0,0.0,1.0))

func reach(id: String, snow: float) -> float:
    var metres: Vector2 = KINDS[id].reach
    return lerpf(metres.x,metres.y,_thickness(snow))

func spread(id: String, snow: float) -> Vector2:
    return KINDS[id].spread[0].lerp(KINDS[id].spread[1],_thickness(snow))

## The strength of a beam that is seen from the side.
func full(night: float, snow: float) -> float:
    return lerpf(SNOWY_DAY*snow,lerpf(CLEAR,BLIZZARD,_thickness(snow)),smoothstep(0.0,0.52,night))

## The share of it for an eye at this place. Along the beam one would look through all of it, as through milk: nearly
## none from behind, so that the glass and the road stay clear, none from within, and little near the lamps.
func seen_from(id: String, eye: Vector3, snow: float) -> float:
    var pair: Pair = pairs[id]
    var kind: Dictionary = KINDS[id]
    var from := pair.sources[0].transform.basis.inverse()*(lamps.to_local(eye)-_middle(pair)) # the beam looks to -Z
    var beside := Vector2(maxf(absf(from.x)-absf(pair.sources[0].position.x),0.0),from.y)
    var ahead: float = kind.lens-from.z
    # Also beyond its end: from there one looks into the lamps, and the halos of lamp_halos.gd are the glare.
    var outside := 1.0
    if ahead>0.0:
        outside = smoothstep(1.0,1.8,(beside/(spread(id,snow)*ahead)).length())
    var line := from-Vector3(0,0,-0.4*pair.length)
    var across := Vector2(line.x,line.y).length()/maxf(line.length(),0.01)
    var thick := _thickness(snow)
    var share := outside*smoothstep(0.0,lerpf(ALONG.x,ALONG.y,thick),across)*smoothstep(0.5,7.0,from.length())
    share *= lerpf(1.0,lerpf(SLANTED,1.0,smoothstep(SLANT.x,SLANT.y,across)),thick)
    return share*smoothstep(LEAST.x,LEAST.y,share)

## For checks.
func strength(id: String) -> float:
    return pairs[id].strength if pairs[id].nodes[0].is_visible_in_tree() else 0.0

func length(id: String) -> float:
    return pairs[id].length
