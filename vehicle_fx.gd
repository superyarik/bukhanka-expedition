extends Node3D
## Dust from dry ground behind the wheels, and the exhaust of the motor: one MultiMesh for each, for the whole
## van. As with the waves of the wheels (ford_visuals.gd) a puff is written once, at its birth, and the shader
## moves it by the clock of its pool; a pool without a living puff is hidden. Puffs lie in world space: this node
## stays at the origin. --gfx-disable=dust,exhaust: there is no such pool.
const GraphicsProfile = preload("res://graphics_profile.gd")
const PUFF := "res://vehicle_puff.gdshader"

const EXHAUST_RATE := 13.0  # puffs a second at full throttle: a smaller pool gives them shorter lives
const SPARE := 0.9          # of a pool is given out, so that no puff has to give way to a new one
const LATE := 0.1           # seconds: births that a long frame has missed are made up for no farther back

const DRY_GROUND: Array[String] = ["Dirt","Gravel"] # surfaces that raise dust, where they are bare and dry
const LOOK := 0.5           # metres: a wheel asks for the ground again after so much way
const SNOWED := 0.19        # of the cover: from here on the snow has ruts (winter_weather.gd) and the ground no dust
const ROLL := Vector2(8.0/3.6,8.5)  # metres a second: from here a rolling wheel raises dust, and here the most
const LAST_AXLE := 1.0      # metres from the middle of the van: only the last axle of both vans stands farther out
const SPIN := Vector2(0.5,1.3) # metres a second: so much faster than the ground does a rim begin to raise it, and raise the most
const SLIGHT := 0.018       # a force below this shows nothing, as with the clods
const THICK := 0.75         # the strength of a puff in a pool of 96
const LIFT := 0.25          # metres from the ground to the middle of a new puff
const DUSTY := Color("#d2c8b6") # dry dust is paler than the ground it comes from
const SUNLIT := 1.4         # the ground under the sun is so much lighter than GraphicsLighting.daylight says

## The way of one wheel over the ground.
class Track:
    var from := Vector3.INF # where it has looked at the ground
    var dry := true         # what it found there
    var tint := Color.WHITE
    var asked := -INF       # when it was last on dry ground with dust to raise, on _time
    var gave := -INF        # and when a puff of it last came

class Pool:
    var node := MultiMeshInstance3D.new()
    var life: float
    var rate: float     # puffs a second, at most
    var births := PackedFloat32Array() # of every puff, on `clock`
    var next := 0       # the oldest puff, or a free one
    var clock := 0.0    # seconds since there have been puffs
    var last := 0.0     # the last birth
    func alive() -> int:
        var count := 0
        for i in node.multimesh.visible_instance_count: count += int(clock-births[i]<life)
        return count

var course: Node3D
var dust: Pool    # null without dust
var exhaust: Pool # null without exhaust
var _tracks: Array[Track] = []
var _time := 0.0
var _before := 0.0                # the same a frame ago: a wheel that has asked since then waits for its turn
var _turn := 0.0                  # when the next puff of dust may come, from whichever wheel
var _raised := 0                  # puffs of dust so far
var _art: Node3D
var _pipe := Transform3D.IDENTITY # its end, in the frame of _art
var _pull := 0.0                  # how hard the motor works, smoothed: a change of gear lets go for a moment
var _due := 0.0                   # when the next puff of exhaust may come
var _flying := false
var _day := Vector3.ONE
var _rng := RandomNumberGenerator.new()

func _init() -> void:
    _rng.randomize()
    for i in 8:
        _tracks.append(Track.new())

## Call it again with another profile: nothing of the former one stays.
func set_profile(profile: Dictionary) -> void:
    for pool: Pool in [dust,exhaust]:
        if pool != null:
            pool.node.free()
    dust = _make_pool("WheelDust",profile.dust_cap,profile.dust_life,{&"drag":1.6,&"rise":0.2,&"grow":6.0,&"wide":profile.puff_wide}) if not GraphicsProfile.disabled("dust") else null
    exhaust = _make_pool("Exhaust",profile.exhaust_cap,SPARE*profile.exhaust_cap/EXHAUST_RATE,{&"drag":1.5,&"rise":0.3,&"grow":2.0,&"wide":profile.puff_wide}) if not GraphicsProfile.disabled("exhaust") else null
    set_daylight(_day)

func _make_pool(label: String,cap: int,life: float,numbers: Dictionary) -> Pool:
    var pool := Pool.new()
    pool.life = life
    pool.rate = SPARE*cap/life
    pool.births.resize(cap)
    var material := ShaderMaterial.new()
    material.shader = load(PUFF)
    material.render_priority = 1 # after the water, the waves and the tracks, before the glass of the van
    material.set_shader_parameter(&"grain",load("res://art/water/ripples.png"))
    material.set_shader_parameter(&"life",pool.life)
    for name: StringName in numbers:
        material.set_shader_parameter(name,numbers[name])
    var many := MultiMesh.new()
    many.transform_format = MultiMesh.TRANSFORM_3D
    many.use_colors = true
    many.mesh = _octagon()
    many.instance_count = cap
    many.visible_instance_count = 0
    many.custom_aabb = AABB(Vector3(-900,-90,-750),Vector3(1800,390,1800)) # the map, as for the spray
    pool.node.name = label
    pool.node.multimesh = many
    pool.node.material_override = material
    pool.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    pool.node.hide()
    add_child(pool.node)
    return pool

## Round the disc of radius 1: a square would draw a quarter more of nothing.
static func _octagon() -> ArrayMesh:
    var points := PackedVector3Array()
    var indices := PackedInt32Array()
    for i in 8:
        var at := Vector2.from_angle((i+0.5)*TAU/8.0)/cos(PI/8.0)
        points.append(Vector3(at.x,at.y,0.0))
        if i>1:
            indices.append_array([0,i-1,i])
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = points
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return mesh

## The van whose motor runs: its visible body, and the end of the pipe in the frame of that body, +Z the way out.
func bind_vehicle(art: Node3D,exhaust_local: Transform3D) -> void:
    _art = art
    _pipe = exhaust_local
    reset_emitters()

## For a new place of the van. What is in the air already fades out where it is.
func reset_emitters() -> void:
    for i in _tracks.size():
        _tracks[i].from = Vector3.INF
        _tracks[i].asked = -INF
        _tracks[i].gave = -1000.0-i # the last axle first
    _pull = 0.0
    _due = 0.0

## The puffs take no lamps: GraphicsLighting.daylight is all they know of the light.
func set_daylight(level: Vector3) -> void:
    _day = level.min(Vector3.ONE)
    if dust != null: # as light as the ground below it, by day and by night
        dust.node.material_override.set_shader_parameter(&"day",_day*lerpf(1.0,SUNLIT,smoothstep(0.5,1.0,_day.y)))
    if exhaust != null:
        exhaust.node.material_override.set_shader_parameter(&"day",_day)

## A wheel stands or rolls on the ground. True: it raises dust there, and that is all that shows of this contact.
## False: it is left to the others. lab.gd asks water and wet clay first, and the clods of mud_spray.gd after
## this: they have the soft ground, the grass and the snow. The drift pad has its own surface.
## power: the throttle of a driven wheel in gear, else 0.
func push_contact(index: int,wheel: Wheel,surface: String,power: float,snow: float) -> bool:
    if dust == null or snow >= SNOWED or surface not in DRY_GROUND:
        return false
    var rim := absf(wheel.spin*wheel.tire_radius)
    var along := wheel.local_velocity.z
    var spin := smoothstep(SPIN.x,SPIN.y,rim-absf(along))*smoothstep(0.18,0.78,power)
    var speed := Vector2(wheel.local_velocity.x,along).length()
    var roll := 0.0
    if speed >= ROLL.x and wheel.position.z*along < -LAST_AXLE*absf(along):
        var slide := maxf(absf(wheel.local_velocity.x),absf(along)-rim)
        roll = minf(lerpf(0.2,0.9,smoothstep(ROLL.x,ROLL.y,speed))+0.15*smoothstep(1.0,4.0,slide),1.0)
    if maxf(roll,spin) < SLIGHT: # only now: a look at the ground costs more than all the rest
        return false
    var track := _tracks[index]
    var at := wheel.last_collision_point
    if track.from.distance_squared_to(at) > LOOK*LOOK*(1.0+0.1*index): # a little later for each, so that not all look in one frame
        var ground: Color = course.dust_ground(at.x,at.z)
        # At the edge of dry ground a wheel keeps to what it has found.
        track.dry = ground.a < (1.0 if track.from == Vector3.INF else 1.15 if track.dry else 0.85)
        track.tint = ground
        track.from = at
    if not track.dry:
        return false
    track.asked = _time
    if _time >= _turn and _tracks.all(func(other: Track) -> bool: return other.gave >= track.gave or other.asked < _before):
        _raise_dust(track,wheel,maxf(roll,spin)*(1.0-snow/SNOWED),spin > roll,speed)
    return true

func _raise_dust(track: Track,wheel: Wheel,force: float,spins: bool,speed: float) -> void:
    # The wheels take turns: the one that has waited longest is next. What a slow van raises stays in the
    # picture, and a fast one leaves it behind: it has twice as much, and the puffs lie about as close.
    var every := (2.0-smoothstep(3.0,11.0,speed))/dust.rate
    _turn = maxf(_turn,_time-LATE)+every
    # The last axle counts as waiting four turns longer: the camera sees its dust, and the body hides the rest.
    track.gave = _time-(4.0*every if wheel.position.z*signf(wheel.spin) > LAST_AXLE else 0.0)
    var normal := wheel.last_collision_normal
    var back := wheel.global_basis.z.slide(normal).normalized()
    var side := normal.cross(back)
    # Few puffs in even steps make one trail, by chance they would make heaps and holes.
    _raised += 1
    var across := fposmod(_raised*0.7549,1.0)
    var along := fposmod(_raised*0.5698,1.0)
    var drift: Vector3
    if spins: # thrown out from under the van, or nobody behind it would see them
        drift = back*signf(wheel.spin)*clampf(absf(wheel.spin*wheel.tire_radius),3.0,6.0)*lerpf(0.3,0.9,along)+normal*_rng.randf_range(0.4,1.1)
    else: # the air behind the van drags it along for a while
        drift = back*wheel.local_velocity.z*lerpf(0.25,0.4,along)+normal*_rng.randf_range(0.3,0.8)*force
    var tint := track.tint.lerp(DUSTY,0.8)
    tint.a = 1.0-pow(1.0-THICK*sqrt(force)*_rng.randf_range(0.7,1.0),pow(96.0/dust.births.size(),0.4))
    _leave_puff(dust,wheel.last_collision_point+normal*LIFT+side*lerpf(-0.45,0.45,across),
        drift+side*_rng.randf_range(-0.6,0.6),lerpf(0.55,0.92,force)*(1.0+0.7*smoothstep(8.0,16.0,speed))*_rng.randf_range(0.9,1.15),LIFT,Vector2(normal.x,normal.z),tint)

## Once a frame, after the contacts. cold: how much winter is in the air.
func advance(dt: float,car: Vehicle,cold: float,flying: bool) -> void:
    _before = _time
    _time += dt
    if flying != _flying: # take-off, landing
        _flying = flying
        reset_emitters()
    if exhaust != null and not flying and car.motor_rpm > car.idle_rpm*0.5:
        _smoke(dt,car,cold)
    for pool: Pool in [dust,exhaust]:
        if pool == null or not pool.node.visible:
            continue
        pool.clock += dt
        if pool.clock-pool.last < pool.life:
            pool.node.material_override.set_shader_parameter(&"now",pool.clock)
        else:
            pool.next = 0
            pool.clock = 0.0
            pool.node.multimesh.visible_instance_count = 0
            pool.node.hide()

## The motor is asked itself, not its sound: key F changes nothing here.
func _smoke(dt: float,car: Vehicle,cold: float) -> void:
    var revs := clampf((car.motor_rpm-car.idle_rpm)/(car.max_rpm-car.idle_rpm),0.0,1.0)
    _pull = lerpf(_pull,clampf(0.75*car.throttle_amount+0.35*revs,0.0,1.0),1.0-exp(-5.0*dt))
    if _time < _due:
        return
    _due = _time+lerpf(0.17,1.0/EXHAUST_RATE,_pull)
    var out := _art.global_transform*_pipe
    var way := out.basis.z.normalized()
    var tint := Color("#c3c6cc").lerp(Color("#65615d"),_pull).lerp(Color("#eef3f6"),cold)
    tint.a = (lerpf(0.34,0.42,_pull)+0.2*cold)/(1.0+0.06*car.linear_velocity.length())
    var drift := way*lerpf(0.6,2.8,_pull)*_rng.randf_range(0.7,1.1)+car.linear_velocity*0.25
    drift += Vector3(_rng.randf_range(-0.12,0.12),_rng.randf_range(-0.05,0.12),_rng.randf_range(-0.12,0.12))*(1.0+_pull)
    _leave_puff(exhaust,out.origin,drift,lerpf(0.22+0.09*cold,0.5+0.03*cold,_pull)*_rng.randf_range(0.85,1.15),
        _pipe.origin.y+car.wheel_array[-1].tire_radius,Vector2.ZERO,tint)

## slope: x and z of the normal of the ground; lift: metres from the place down to it.
func _leave_puff(pool: Pool,place: Vector3,velocity: Vector3,radius: float,lift: float,slope: Vector2,tint: Color) -> void:
    var many := pool.node.multimesh
    # No axes: numbers for the shader.
    many.set_instance_transform(pool.next,Transform3D(Vector3(pool.clock,radius,lift),velocity,Vector3(slope.x,slope.y,0.0),place))
    many.set_instance_color(pool.next,tint)
    pool.births[pool.next] = pool.clock
    pool.last = pool.clock
    many.visible_instance_count = maxi(many.visible_instance_count,pool.next+1)
    pool.next = (pool.next+1)%pool.births.size()
    pool.node.show()
