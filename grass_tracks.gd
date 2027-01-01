extends Node3D
## World-space, feathered ribbons stamped only by wheels actually touching grass.
const STEPS_PER_CHUNK := 92
const CHUNK_LIMIT := 34
const TIRE_SPACING := 0.49
var segment_count := 0
var vehicle: Vehicle
var course: Node3D
var undergrowth: Node3D # the plants under a track lie flat
var heads: Dictionary = {}
var baked: Array[MeshInstance3D] = []
var working: MeshInstance3D
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()
var mat: StandardMaterial3D
var refresh := 0.0
var pending := false
var snow_mode := false
var snow_cover := 0.0

func clear_all() -> void:
    cut_paths()
    if is_instance_valid(working):
        working.queue_free()
    for chunk in baked:
        chunk.queue_free()
    baked.clear()
    working = null
    pending = false
    segment_count = 0
    vertices.clear()
    normals.clear()
    colors.clear()
    indices.clear()
    if undergrowth != null and not snow_mode: # the thaw ends the ruts, but the tracks in the grass stay
        undergrowth.stand_up()

func setup(car: Vehicle, ground: Node3D) -> void:
    vehicle = car
    course = ground
    undergrowth = ground.get_node_or_null("Undergrowth")
    mat = StandardMaterial3D.new()
    mat.vertex_color_use_as_albedo = true
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    mat.roughness = 1.0
    mat.no_depth_test = false

func cut_paths() -> void:
    heads.clear()

## One triangle in the vertex format of the ribbons, for the shader warm-up.
func probe_mesh() -> ArrayMesh:
    var buffer := []
    buffer.resize(Mesh.ARRAY_MAX)
    buffer[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO,Vector3.RIGHT,Vector3.BACK])
    buffer[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP])
    buffer[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE,Color.WHITE,Color.WHITE])
    buffer[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2])
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,buffer)
    return mesh

func mesh_triangles() -> int:
    return segment_count*6 if is_instance_valid(working) and working.mesh != null else 0

func _edge(pos: Vector3, expected: Vector3) -> Vector3:
    var q := PhysicsRayQueryParameters3D.create(pos+Vector3.UP*0.58,pos-Vector3.UP*0.72,1,[vehicle.get_rid()])
    var hit := get_world_3d().direct_space_state.intersect_ray(q)
    if not hit.is_empty():
        var point: Vector3 = hit["position"]
        var coll = hit["collider"]
        if absf(point.y-expected.y) < 0.34 and is_instance_valid(coll) and not coll.is_in_group("SceneryCollision"):
            return point + Vector3.UP*0.025
    return pos + Vector3.UP*0.027

func _section(hit: Vector3, normal: Vector3, side: Vector3, width: float, tone: Color, strength: float) -> Dictionary:
    side = side.slide(normal).normalized()
    if side.length_squared() < 0.2:
        side = Vector3.RIGHT
    var lift := Vector3.UP*0.033 if snow_mode else Vector3.ZERO
    var a := _edge(hit-side*width*0.5,hit) + lift
    var b := _edge(hit+side*width*0.5,hit) + lift
    return {
        "p": hit, "normal": normal, "color": tone, "strength": strength,
        "line": PackedVector3Array([a,a.lerp(b,0.19),a.lerp(b,0.81),b])
    }

## The bed of a ford takes no ruts: they would be drawn over the clear water of a PC, which hides the snow there.
func _wet(row: Dictionary) -> bool:
    for j in [1,2]: # the edges of what is seen; the ribbon lies 0.058 m over the ground
        if is_finite(course.water_y_at_contact(row["line"][j]-Vector3.UP*0.058)):
            return true
    return false

func _start_chunk() -> void:
    working = MeshInstance3D.new()
    working.name = "TireTracksChunk"
    working.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(working)
    vertices.clear()
    normals.clear()
    colors.clear()
    indices.clear()

func _store(a: Dictionary,b: Dictionary) -> void:
    if working == null:
        _start_chunk()
    var i := vertices.size()
    for row in [a,b]:
        vertices.append_array(row["line"])
        for j in 4:
            normals.append(row["normal"])
            var color: Color = row["color"]
            color.a = float(row["strength"]) if j==1 or j==2 else 0.0
            colors.append(color)
    for j in 3:
        var k := i+j
        indices.append_array(PackedInt32Array([k,k+4,k+1,k+1,k+4,k+5]))
    segment_count += 1
    pending = true
    if undergrowth != null:
        undergrowth.press(b["p"])
    if vertices.size() >= STEPS_PER_CHUNK*8:
        _flush()
        baked.append(working)
        working = null
        if baked.size() >= CHUNK_LIMIT:
            # The plants under it stay flat.
            var old: MeshInstance3D = baked.pop_front()
            old.queue_free()
            segment_count -= STEPS_PER_CHUNK

func _flush() -> void:
    if not pending or working==null or indices.is_empty():
        return
    var buffer := []
    buffer.resize(Mesh.ARRAY_MAX)
    buffer[Mesh.ARRAY_VERTEX] = vertices
    buffer[Mesh.ARRAY_NORMAL] = normals
    buffer[Mesh.ARRAY_COLOR] = colors
    buffer[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,buffer)
    mesh.surface_set_material(0,mat)
    working.mesh = mesh
    pending = false

func sample_wheels(dt: float) -> void:
    refresh -= dt
    var velocity := vehicle.linear_velocity
    var moving := Vector2(velocity.x,velocity.z).length() > 0.29
    for i in vehicle.wheel_array.size():
        var wheel: Wheel = vehicle.wheel_array[i]
        var hit := wheel.last_collision_point
        var normal := wheel.last_collision_normal
        var coll = wheel.last_collider
        if not moving or not wheel.is_colliding() or not is_instance_valid(coll) or coll.is_in_group("SceneryCollision") or wheel.spring_force < 30.0 or normal.y < 0.54:
            heads.erase(i)
            continue
        var prev: Dictionary = heads.get(i,{})
        if not prev.is_empty():
            var previous: Vector3 = prev["p"]
            if previous.distance_squared_to(hit) < TIRE_SPACING*TIRE_SPACING:
                continue
        if snow_mode and (not coll.has_meta("winter_ground") or (course.expedition_ford_at(hit.x,hit.z) and hit.y < course.ford_water_y()-0.02)):
            heads.erase(i)
            continue
        if not snow_mode and course.grass_coverage(hit.x,hit.z) < 0.66:
            heads.erase(i)
            continue
        var tint: Color = course.track_tint(hit.x,hit.z)
        var slip := maxf(0.0,absf(wheel.spin*wheel.tire_radius)-absf(wheel.local_velocity.z))
        var weight := clampf(wheel.spring_force/5800.0,0.26,1.0)
        var shade := clampf(0.39+0.18*weight+0.14*smoothstep(0.75,4.0,slip),0.38,0.70)
        if snow_mode:
            tint = Color("#556977").lerp(tint,0.19)
            shade = clampf(0.59+weight*0.20+0.12*smoothstep(0.4,4.0,slip),0.60,0.91)
        var width := clampf(wheel.tire_width*(1.34 if snow_mode else 1.12),0.22,0.74 if vehicle.eight_by_eight_variant>=0 else (0.34 if snow_mode else 0.32))
        var row := _section(hit,normal,wheel.global_basis.x,width,tint,shade)
        if snow_mode and _wet(row):
            heads.erase(i)
            continue
        heads[i] = row
        if not prev.is_empty() and (prev["p"] as Vector3).distance_squared_to(hit) <= 3.4 and (prev["normal"] as Vector3).dot(normal)>0.72:
            _store(prev,row)
    if refresh <= 0.0:
        refresh = 0.10
        _flush()
