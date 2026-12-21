extends MultiMeshInstance3D
## Short-lived, world-space clods; capped pool, no changes to vehicle physics.
const CAP := 148
class Clod:
    var position := Vector3.ZERO
    var velocity := Vector3.ZERO
    var axis := Vector3.UP
    var color := Color.WHITE
    var scale_v := Vector3.ONE
    var angle := 0.0
    var life := 0.0
    var age := 0.0

var pool: Array[Clod] = []
var rng := RandomNumberGenerator.new()
var active_count := 0
var last_origin := Vector3.ZERO
var last_velocity := Vector3.ZERO
var total_spawned := 0
var rate_credit: Dictionary = {}

func _ready() -> void:
    rng.randomize()
    var shape := SphereMesh.new()
    shape.radius = 1.0
    shape.height = 1.65
    shape.radial_segments = 5
    shape.rings = 2
    var mat := StandardMaterial3D.new()
    mat.vertex_color_use_as_albedo = true
    mat.roughness = 0.97
    shape.material = mat
    var instances := MultiMesh.new()
    instances.transform_format = MultiMesh.TRANSFORM_3D
    instances.use_colors = true
    instances.mesh = shape
    instances.instance_count = CAP
    instances.visible_instance_count = 0
    multimesh = instances
    cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    for i in CAP:
        pool.append(Clod.new())

func reset_wheel(index: int) -> void:
    rate_credit.erase(index)

func emit_wheel(index: int, origin: Vector3, normal: Vector3, back: Vector3, speed: float, intensity: float, dt: float, grass: bool) -> void:
    var count: float = rate_credit.get(index,0.0) + dt*lerpf(9.0,66.0,intensity)
    var burst := mini(6,floori(count))
    rate_credit[index] = fposmod(count,1.0)
    var side := normal.cross(back).normalized()
    for i in burst:
        if active_count >= CAP:
            return
        var piece := pool[active_count]
        piece.position = origin + side*rng.randf_range(-0.09,0.09) + back*rng.randf_range(0.0,0.105)
        piece.velocity = back * clampf(speed*rng.randf_range(0.44,0.78),1.25,8.2) + normal * rng.randf_range(1.05,3.8) + side*rng.randf_range(-1.6,1.6)
        var r := rng.randf_range(0.020,0.067)*lerpf(0.75,1.10,intensity)
        piece.scale_v = Vector3(r*1.14,r*.74,r*rng.randf_range(0.72,1.26))
        piece.axis = Vector3(rng.randf_range(-1.0,1.0),rng.randf_range(0.38,1.0),rng.randf_range(-1.0,1.0)).normalized()
        piece.angle = rng.randf_range(0.0,TAU)
        piece.life = rng.randf_range(0.36,0.68)
        piece.age = 0.0
        var base := Color("#685039") if grass else Color("#5c3c28")
        piece.color = base.lerp(Color("#94714e"),rng.randf_range(0.0,0.58))
        last_origin = origin
        last_velocity = piece.velocity
        total_spawned += 1
        active_count += 1

func advance(dt: float) -> void:
    var i := 0
    while i < active_count:
        var piece := pool[i]
        piece.age += dt
        if piece.age >= piece.life:
            active_count -= 1
            pool[i] = pool[active_count]
            pool[active_count] = piece
            continue
        piece.velocity += Vector3.DOWN * (10.4*dt)
        piece.velocity *= maxf(0.0,1.0 - 0.67*dt)
        piece.position += piece.velocity * dt
        piece.angle += 8.0*dt
        var fade := 1.0 - 0.90*smoothstep(piece.life*0.68,piece.life,piece.age)
        multimesh.set_instance_transform(i,Transform3D(Basis(piece.axis,piece.angle).scaled(piece.scale_v*fade),piece.position))
        multimesh.set_instance_color(i,piece.color)
        i += 1
    if multimesh.visible_instance_count != active_count:
        multimesh.visible_instance_count = active_count

func clear() -> void:
    active_count = 0
    rate_credit.clear()
    if multimesh != null:
        multimesh.visible_instance_count = 0
