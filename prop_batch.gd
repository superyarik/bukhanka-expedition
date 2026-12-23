extends RefCounted
## Collects simple shapes and draws each kind with one MultiMesh. Every shape is one metre in size:
## the scale of a part is its real size in metres. Parts are split by `group`, so a far group may get
## its own draw distance and the groups cull apart.
var group := "Parts"
var origin := Vector3.ZERO           # added to every position and collider
var body: StaticBody3D               # colliders go here
var shapes := {}                     # extra meshes by name, for `add` and `put`
var _parts := {}
var matte_skin: StandardMaterial3D
var bright_skin: StandardMaterial3D

func _init() -> void:
    matte_skin = StandardMaterial3D.new()
    matte_skin.vertex_color_use_as_albedo = true
    matte_skin.roughness = 0.95
    bright_skin = StandardMaterial3D.new()
    bright_skin.vertex_color_use_as_albedo = true
    bright_skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

## A basis whose y axis looks along `up`; `flat` is the direction of the thin side (local z).
static func aim(up: Vector3, flat := Vector3.BACK) -> Basis:
    var y := up.normalized()
    var x := y.cross(flat)
    if x.length() < 0.001:
        x = y.cross(Vector3.RIGHT)
    x = x.normalized()
    return Basis(x,y,x.cross(y))

func add(shape: String, at: Transform3D, tint: Color, bright := false) -> void:
    var key := "%s|%s|%s" % [group,shape,"1" if bright else "0"]
    if not _parts.has(key):
        _parts[key] = []
    at.origin += origin
    _parts[key].append([at,tint])

func box(p: Vector3, size: Vector3, tint: Color, turn := Basis.IDENTITY, bright := false) -> void:
    add("box",Transform3D(turn.scaled_local(size),p),tint,bright)

## A shape set at `p` and scaled to `size`, y along `up`.
func put(shape: String, p: Vector3, size: Vector3, tint: Color, turn := Basis.IDENTITY, bright := false) -> void:
    add(shape,Transform3D(turn.scaled_local(size),p),tint,bright)

## A part stretched from `a` to `b`: `thick` is its width and depth.
func bar(a: Vector3, b: Vector3, thick: Vector2, tint: Color, shape := "box", flat := Vector3.BACK) -> void:
    var along := b-a
    add(shape,Transform3D(aim(along,flat).scaled_local(Vector3(thick.x,along.length(),thick.y)),(a+b)*0.5),tint)

func collider(p: Vector3, size: Vector3, turn := Basis.IDENTITY, to: StaticBody3D = null) -> void:
    var shape := CollisionShape3D.new()
    var volume := BoxShape3D.new()
    volume.size = size
    shape.shape = volume
    shape.transform = Transform3D(turn,p+origin)
    (to if to else body).add_child(shape)

## A box collider that lies along `a`-`b`, as `bar` draws it.
func bar_collider(a: Vector3, b: Vector3, thick: Vector2, flat := Vector3.BACK, to: StaticBody3D = null) -> void:
    var along := b-a
    collider((a+b)*0.5,Vector3(thick.x,along.length(),thick.y),aim(along,flat),to)

## A low round heap that stands on `p`; `size` is its width, height and length. A vehicle may drive over it.
func mound(p: Vector3, size: Vector3, tint: Color, turn := Basis.IDENTITY, to: StaticBody3D = null) -> void:
    put("mound",p,size,tint,turn)
    if to == null:
        return
    var shape := CollisionShape3D.new()
    var hull := ConvexPolygonShape3D.new()
    var points := PackedVector3Array()
    for point: Vector3 in mound_points(8,4):
        points.append(point*size)
    hull.points = points
    shape.shape = hull
    shape.transform = Transform3D(turn,p+origin)
    to.add_child(shape)

## Points of the unit mound: half a metre wide, one metre high, the foot on y = 0.
static func mound_points(around: int, up: int) -> PackedVector3Array:
    var points := PackedVector3Array()
    for j in up:
        var r := 1.0-float(j)/up
        for i in around:
            var a := TAU*i/around
            points.append(Vector3(cos(a)*r*0.5,pow(1.0-r*r,1.4),sin(a)*r*0.5))
    points.append(Vector3(0,1,0))
    return points

static func _mound_mesh() -> ArrayMesh:
    var around := 12
    var up := 5
    var points := mound_points(around,up)
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(0)
    for j in up:
        for i in around:
            var n := (i+1)%around
            var a := points[j*around+i]
            var b := points[j*around+n]
            if j == up-1:
                for point: Vector3 in [a,b,points[up*around]]:
                    st.add_vertex(point)
                continue
            var c := points[(j+1)*around+n]
            var d := points[(j+1)*around+i]
            for point: Vector3 in [a,c,d,a,b,c]:
                st.add_vertex(point)
    st.index()
    st.generate_normals()
    return st.commit()

func solid(p: Vector3, size: Vector3, tint: Color, to: StaticBody3D = null) -> void:
    box(p,size,tint)
    collider(p,size,Basis.IDENTITY,to)

func count() -> int:
    var total := 0
    for key: String in _parts:
        total += (_parts[key] as Array).size()
    return total

static func _meshes() -> Dictionary:
    var drum := CylinderMesh.new()
    drum.height = 1.0
    drum.radial_segments = 12
    drum.rings = 1
    var rod := CylinderMesh.new()
    rod.height = 1.0
    rod.top_radius = 0.3
    rod.radial_segments = 7
    rod.rings = 1
    var cone := CylinderMesh.new()
    cone.height = 1.0
    cone.top_radius = 0.0
    cone.radial_segments = 10
    cone.rings = 1
    var spike := CylinderMesh.new()
    spike.height = 1.0
    spike.top_radius = 0.0
    spike.radial_segments = 4
    spike.rings = 1
    var blob := SphereMesh.new()
    blob.radial_segments = 10
    blob.rings = 5
    var ball := SphereMesh.new()
    ball.radial_segments = 14
    ball.rings = 7
    var ring := TorusMesh.new()
    ring.inner_radius = 0.34
    ring.outer_radius = 0.5
    ring.rings = 18
    ring.ring_segments = 6
    var wedge := PrismMesh.new()
    var ramp := PrismMesh.new()
    ramp.left_to_right = 0.0
    return {"box":BoxMesh.new(),"drum":drum,"rod":rod,"cone":cone,"spike":spike,"blob":blob,"ball":ball,"ring":ring,"wedge":wedge,"ramp":ramp,"mound":_mound_mesh()}

## Builds the MultiMeshes under `parent`. `reach` gives a draw distance in metres to the groups named in it;
## `no_shadow` lists groups of small parts that cast no shadow.
func flush(parent: Node3D, reach := {}, no_shadow: Array = []) -> void:
    var meshes := _meshes()
    meshes.merge(shapes)
    for key: String in _parts:
        var list: Array = _parts[key]
        var names := key.split("|")
        var multi := MultiMesh.new()
        multi.transform_format = MultiMesh.TRANSFORM_3D
        multi.use_colors = true
        multi.mesh = meshes[names[1]]
        multi.instance_count = list.size()
        for i in list.size():
            multi.set_instance_transform(i,list[i][0])
            multi.set_instance_color(i,list[i][1])
        var node := MultiMeshInstance3D.new()
        node.name = "%s_%s%s" % [names[0],names[1],"_bright" if names[2] == "1" else ""]
        node.multimesh = multi
        node.material_override = bright_skin if names[2] == "1" else matte_skin
        if reach.has(names[0]):
            node.visibility_range_end = reach[names[0]]
            node.visibility_range_end_margin = 12.0
        if names[0] in no_shadow or names[2] == "1":
            node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        parent.add_child(node)
    _parts.clear()
