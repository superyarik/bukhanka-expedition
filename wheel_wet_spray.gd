extends Node3D
## Visual-only, shared world-space pools. Each wheel stays independently sampled.
const WATER_CAP := 280
const MUD_CAP := 208
const FOAM_CAP := 72

class Piece:
    var p := Vector3.ZERO
    var v := Vector3.ZERO
    var size := 0.0
    var age := 0.0
    var life := 0.0
    var tint := Color.WHITE
    var long := 1.0

class Batch:
    var pool: Array[Piece] = []
    var instance: MultiMeshInstance3D
    var live := 0
    func start() -> Piece:
        if live >= pool.size():
            return null
        var item := pool[live]
        item.age = 0.0
        live += 1
        return item
    func remove(i: int) -> void:
        live -= 1
        var dead := pool[i]
        pool[i] = pool[live]
        pool[live] = dead

var _water := Batch.new()
var _mud := Batch.new()
var _foam := Batch.new()
var _rng := RandomNumberGenerator.new()
var _credit: Dictionary = {}
var waves: Node3D # ford_visuals.gd draws the waves of the same contacts; none with --gfx-disable=water
var water_sources := 0
var last_water_origin := Vector3.ZERO
var last_water_velocity := Vector3.ZERO
var water_count: int:
    get: return _water.live
var mud_count: int:
    get: return _mud.live
var foam_count: int:
    get: return _foam.live
var total_water := 0
var total_mud := 0

func _ready() -> void:
    _rng.randomize()
    _make_batch(_water,"WaterDrops",WATER_CAP,_drop_mesh(false))
    _make_batch(_mud,"WetMudClods",MUD_CAP,_drop_mesh(true))
    var quad := QuadMesh.new()
    quad.orientation = PlaneMesh.FACE_Y
    quad.size = Vector2(2.0,2.0)
    var shader := Shader.new()
    shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 day = vec3(1.0);
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
    vec2 p = (UV - vec2(.5))*2.0;
    float d = length(p);
    float a = atan(p.y,p.x);
    float wobble = .035*sin(a*7.0)+.022*cos(a*13.0);
    float ring = 1.0-smoothstep(.035,.13,abs(d-(.75+wobble)));
    float broken = .45+.55*smoothstep(-.4,.65,sin(a*5.0+.7));
    float bubbles = (1.0-smoothstep(.03,.13,abs(d-.43)))*.21;
    ALBEDO = tint.rgb*day;
    ALPHA = tint.a*(ring*broken+bubbles);
}
"""
    var mat := ShaderMaterial.new()
    mat.shader = shader
    mat.render_priority = 1 # after the translucent river surface
    quad.material = mat
    _make_batch(_foam,"FoamRipples",FOAM_CAP,quad)
    _foam.instance.sorting_offset = 0.15
    _water.instance.sorting_offset = 0.22

## The foam takes no light. By day it is as it is painted, at night as grey as the foam on the water of a
## phone (ford_water_simple.gdshader). The drops and the clods have the lights of the scene.
func set_daylight(level: Vector3) -> void:
    var foam: ShaderMaterial = _foam.instance.multimesh.mesh.surface_get_material(0)
    foam.set_shader_parameter(&"day",level.min(Vector3.ONE)*minf(level.y+0.4,1.0))

func _drop_mesh(is_mud: bool) -> SphereMesh:
    var mesh := SphereMesh.new()
    mesh.radius = 1.0
    mesh.height = 2.0
    mesh.radial_segments = 5 if is_mud else 6
    mesh.rings = 2
    var mat := StandardMaterial3D.new()
    mat.vertex_color_use_as_albedo = true
    mat.roughness = 0.83 if is_mud else 0.29
    if not is_mud:
        # Not for the clods: Compatibility shows them the same without it, and without it they
        # share the shader of the dry clods of mud_spray.gd.
        mat.vertex_color_is_srgb = true
        mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        mat.render_priority = 2
        mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
        mat.emission_enabled = true
        mat.emission = Color("#576f76")
        mat.emission_energy_multiplier = 0.19
        mat.disable_receive_shadows = true
    mesh.material = mat
    return mesh

func _make_batch(batch: Batch, label: String, cap: int, shape: Mesh) -> void:
    var m := MultiMesh.new()
    m.transform_format = MultiMesh.TRANSFORM_3D
    m.use_colors = true
    m.mesh = shape
    m.instance_count = cap
    m.visible_instance_count = 0
    # Fixed world bounds, not derived from uninitialized instance transforms.
    m.custom_aabb = AABB(Vector3(-900,-90,-750),Vector3(1800,390,1800))
    batch.instance = MultiMeshInstance3D.new()
    batch.instance.name = label
    batch.instance.multimesh = m
    batch.instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(batch.instance)
    for i in cap:
        batch.pool.append(Piece.new())

func reset_wheel(index: int) -> void:
    for kind in 3:
        _credit.erase(index*3+kind)

func clear() -> void:
    _credit.clear()
    if waves != null:
        waves.clear_waves()
    water_sources = 0
    for b: Batch in [_water,_mud,_foam]:
        b.live = 0
        b.instance.multimesh.visible_instance_count = 0

func _bursts(key: int, rate: float, dt: float, limit: int) -> int:
    var value: float = _credit.get(key,0.0) + rate*minf(dt,.10)
    _credit[key] = fposmod(value,1.0)
    return mini(floori(value),limit)

## speed: of the splash, so also of a wheel that spins on the spot. over_ground: the way of the wheel.
func water(index: int, origin: Vector3, back: Vector3, out: Vector3, speed: float, depth: float, dt: float, over_ground: Vector3) -> void:
    water_sources += 1
    _credit.erase(index*3+2)
    var force := smoothstep(.16,8.0,speed)*lerpf(.58,1.0,smoothstep(.02,.31,depth))
    var n := _bursts(index*3,lerpf(22.0,112.0,force),dt,12)
    var power := clampf(speed,1.0,12.5)
    last_water_origin = origin
    if waves != null:
        waves.push_contact(index,origin,over_ground,dt)
    for i in n:
        var p := _water.start()
        if p == null:
            break
        var fine := _rng.randf()<.44
        p.p = origin + out*_rng.randf_range(-.10,.14) + back*_rng.randf_range(-.12,.17)
        p.v = back*power*_rng.randf_range(.32,.68) + out*lerpf(1.0,5.1,force)*_rng.randf_range(.36,1.04) + Vector3.UP*lerpf(1.65,5.9,force)*_rng.randf_range(.44,1.12)
        p.size = _rng.randf_range(.018,.038) if fine else _rng.randf_range(.034,.078)
        p.size *= lerpf(.75,1.12,force)
        p.long = _rng.randf_range(1.3,2.9)
        p.life = _rng.randf_range(.32,.62) + .32*force
        p.tint = Color("#abc8cb").lerp(Color("#effdf5"),_rng.randf())
        p.tint.a = (.61 if fine else .92)
        last_water_velocity = p.v
        total_water += 1
    for i in _bursts(index*3+1,lerpf(8.0,21.0,force),dt,3):
        var ring := _foam.start()
        if ring == null:
            break
        ring.p = origin + back*_rng.randf_range(.04,.24) + out*_rng.randf_range(.05,.20)
        ring.p.y = origin.y+.009
        ring.v = back*_rng.randf_range(.24,.62) + out*_rng.randf_range(.19,.62)
        ring.life = _rng.randf_range(.72,1.05)
        ring.size = lerpf(.31,.77,force)*_rng.randf_range(.84,1.22)
        ring.long = _rng.randf_range(1.08,1.64)
        ring.tint = Color("#e0f6ed")
        ring.tint.a = lerpf(.48,.78,force)

func mud(index: int, origin: Vector3, normal: Vector3, back: Vector3, out: Vector3, speed: float, slip: float, dt: float) -> void:
    _credit.erase(index*3)
    _credit.erase(index*3+1)
    var force := maxf(smoothstep(.3,8.0,speed)*.73,smoothstep(.45,6.5,slip))
    var n := _bursts(index*3+2,lerpf(24.0,104.0,force),dt,10)
    for i in n:
        var p := _mud.start()
        if p == null:
            break
        p.p = origin + out*_rng.randf_range(-.095,.13) + back*_rng.randf_range(-.085,.14)
        p.v = back*clampf((speed*.67+slip*.44)*_rng.randf_range(.58,1.0),.55,9.0)             + normal*lerpf(1.2,5.3,force)*_rng.randf_range(.56,1.14)             + out*lerpf(.36,2.8,force)*_rng.randf_range(.20,1.15)
        p.size = _rng.randf_range(.031,.096)*lerpf(.82,1.15,force)
        p.long = _rng.randf_range(.94,1.66)
        p.tint = Color("#523329").lerp(Color("#9e7454"),_rng.randf_range(.06,.84))
        p.life = _rng.randf_range(.38,.72) + .18*force
        total_mud += 1

func advance(dt: float) -> void:
    if waves != null:
        waves.advance(dt)
    _advance_batch(_water,dt,0)
    _advance_batch(_mud,dt,1)
    _advance_batch(_foam,dt,2)

func _advance_batch(batch: Batch, dt: float, kind: int) -> void:
    var i := 0
    var mesh := batch.instance.multimesh
    while i<batch.live:
        var p := batch.pool[i]
        p.age += dt
        if p.age >= p.life:
            batch.remove(i)
            continue
        p.p += p.v*dt
        if kind != 2:
            p.v.y -= (10.4 if kind==0 else 13.0)*dt
            p.v *= maxf(0.0,1.0-(.60 if kind==0 else .85)*dt)
        var u := p.age/p.life
        var tint := p.tint
        tint.a *= (1.0-smoothstep(.36,1.0,u))
        var basis: Basis
        if kind == 2:
            var size := p.size*lerpf(.54,1.8,u)
            basis = Basis.from_scale(Vector3(size,1.0,size*p.long))
        else:
            var size := p.size*(1.0-smoothstep(.55,1.0,u)*.86)
            var vertical := p.v.normalized()
            if vertical.length_squared()<.5:
                vertical = Vector3.UP
            var x := (Vector3.RIGHT if absf(vertical.x)<.80 else Vector3.FORWARD).cross(vertical).normalized()
            var elongation := p.long*(.65+.35*(1.0-u))
            basis = Basis(x*size,vertical*size*elongation,x.cross(vertical)*(size*.91))
        mesh.set_instance_transform(i,Transform3D(basis,p.p))
        mesh.set_instance_color(i,tint)
        i += 1
    mesh.visible_instance_count = batch.live
