extends RefCounted
## The look of one bus stop: a board on two posts, a bench and a strip of paint. No colliders, no rules.
## make(stop, numbers, ground) -> Node3D  `stop` is a record of bus_routes.gd, `numbers` are its routes,
##     ground(x, z) -> float is the height of the terrain. The node stands at the sign in world coordinates:
##     add it to a parent at the origin.
## ground_of(course) -> Callable  such a ground(x, z): the ground that is drawn and that the wheels stand on. It
##     differs from course.sample() by up to half a metre between the corners of the coarse outer mesh. Use it for
##     the stops, the queue and the way out. It casts rays: call the result after the first physics frame.
## Meshes and materials are shared by all stops, only the paint has a mesh of its own. A stop is 4 meshes and
## 2 labels: 6 draw calls without shadows. The stops are built after MobileQuality.apply(), so with «Экономный»
## the owner passes them to MobileQuality.limit_far_props(): it takes the shadows off and limits the range.
## The board is parallel to the road. The queue goes back along the road from the sign, so the posts stand 0.9 m
## apart, between the places 0 and 1, and the bench is on the other side.
const Routes := preload("res://bus_routes.gd")
const DARK := Color("#253e42")
const WOOD := Color("#89684a")
const YELLOW := Color("#f2c94c")
const WORDS := Color("#fff1cc")
const BOARD := Vector3(1.6,0.5,0.06)
const TOP := 2.2 # m, the height of the posts and of the board
const POST_X := 0.45
const STRIP := Vector3(1.6,0.07,0.08) # the colour of the stop, on top of the board
const BENCH := Vector3(1.2,0.07,0.36)
const BENCH_X := 1.7 # m from the sign, forward along the road
const BENCH_HEIGHT := 0.45
# m of a post or a leg under the ground: the ground slopes. Deeper, and the frame is a prop of 3 m for
# MobileQuality, which leaves it a shadow: two more draw calls with «Экономный».
const SUNK := 0.30
const FONT_SIZE := 44
const TEXT_WIDTH := 1.46
const TEXT_PIXEL := 0.0050 # m, for short names
const PAINT_SIDE := 1.74 # m from the axis of the lane
const PAINT_LENGTH := 5.0
const PAINT_WIDTH := 0.16
const PAINT_LIFT := 0.05
const PAINT_STEPS := 10
const GROUND_REACH := 3.0 # m above and under course.sample()

static var _materials := {} # Color, or "furniture" -> StandardMaterial3D
static var _shapes := {} # name -> Mesh

static func make(stop: Dictionary, numbers: Array, ground: Callable) -> Node3D:
    var post := Routes.sign_point(stop)
    var root := Node3D.new()
    root.name = "BusStop"
    root.position = Vector3(post.x,ground.call(post.x,post.y),post.y)
    # Local -Z looks at the road, +X goes forward along it.
    var stand := Node3D.new()
    stand.rotation.y = stop.yaw+PI*0.5
    root.add_child(stand)
    _part(stand,"Frame",_frame(),_furniture(),Vector3.ZERO,true)
    _part(stand,"Strip",_strip(),_material(Routes.PALETTE[stop.color]),Vector3(0.0,TOP+STRIP.y*0.5,0.0))
    var caption := "А  %s  ·  %s" % [stop.name.to_upper()," · ".join(PackedStringArray(numbers.map(str)))]
    for side: float in [-1.0,1.0]:
        stand.add_child(_label(caption,side))
    var middle := post-Vector2(sin(stop.yaw),cos(stop.yaw))*BENCH_X
    var bench := Vector3(BENCH_X,ground.call(middle.x,middle.y)-root.position.y,0.0)
    _part(stand,"Bench",_bench(),_furniture(),bench,true)
    _part(root,"Paint",_paint(stop,ground,root.position),_material(YELLOW),Vector3.ZERO)
    return root

static func ground_of(course: Node3D) -> Callable:
    return func(x: float, z: float) -> float:
        var guess: float = course.sample(x,z)
        var ray := PhysicsRayQueryParameters3D.create(Vector3(x,guess+GROUND_REACH,z),Vector3(x,guess-GROUND_REACH,z))
        var hit := course.get_world_3d().direct_space_state.intersect_ray(ray)
        # A vehicle or a prop may be in the way.
        if hit and hit.collider is StaticBody3D and not hit.collider.is_in_group("SceneryCollision"):
            return hit.position.y
        return guess

static func _part(parent: Node3D, title: String, mesh: Mesh, material: Material, at: Vector3, shadow := false) -> void:
    var part := MeshInstance3D.new()
    part.name = title
    part.mesh = mesh
    part.material_override = material
    part.position = at
    if not shadow:
        part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(part)

static func _label(caption: String, side: float) -> Label3D:
    var label := Label3D.new()
    label.text = caption
    label.font_size = FONT_SIZE
    label.pixel_size = minf(TEXT_PIXEL,TEXT_WIDTH/ThemeDB.fallback_font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,FONT_SIZE).x)
    label.outline_size = 0 # an outline is one more draw call
    label.modulate = WORDS
    label.position = Vector3(0.0,TOP-BOARD.y*0.5,side*(BOARD.z*0.5+0.01))
    label.rotation.y = 0.0 if side>0.0 else PI
    label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    return label

static func _material(color: Color) -> StandardMaterial3D:
    if not _materials.has(color):
        var material := StandardMaterial3D.new()
        material.albedo_color = color
        material.roughness = 0.86
        _materials[color] = material
    return _materials[color]

## For meshes that carry their colours in the vertices.
static func _furniture() -> StandardMaterial3D:
    if not _materials.has("furniture"):
        var material := StandardMaterial3D.new()
        material.roughness = 0.86
        material.vertex_color_use_as_albedo = true
        material.vertex_color_is_srgb = true
        _materials["furniture"] = material
    return _materials["furniture"]

static func _strip() -> Mesh:
    if not _shapes.has("strip"):
        var box := BoxMesh.new()
        box.size = STRIP
        _shapes["strip"] = box
    return _shapes["strip"]

static func _frame() -> Mesh:
    if not _shapes.has("frame"):
        var post := Vector3(0.08,TOP+SUNK,0.05)
        var height := (TOP-SUNK)*0.5
        _shapes["frame"] = _boxes([[BOARD,Vector3(0.0,TOP-BOARD.y*0.5,0.0),DARK],
            [post,Vector3(-POST_X,height,0.0),DARK],[post,Vector3(POST_X,height,0.0),DARK]])
    return _shapes["frame"]

static func _bench() -> Mesh:
    if not _shapes.has("bench"):
        var tall := BENCH_HEIGHT-BENCH.y
        var leg := Vector3(0.08,tall+SUNK,BENCH.z*0.8)
        var height := (tall-SUNK)*0.5
        _shapes["bench"] = _boxes([[BENCH,Vector3(0.0,BENCH_HEIGHT-BENCH.y*0.5,0.0),WOOD],
            [leg,Vector3(-BENCH.x*0.4,height,0.0),DARK],[leg,Vector3(BENCH.x*0.4,height,0.0),DARK]])
    return _shapes["bench"]

## Several boxes as one mesh: one draw call. Each entry is [size, centre, colour].
static func _boxes(entries: Array) -> Mesh:
    var tool := SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    for entry: Array in entries:
        var box := BoxMesh.new()
        box.size = entry[0]
        var arrays := box.get_mesh_arrays()
        tool.set_color(entry[2])
        for i: int in arrays[Mesh.ARRAY_INDEX]:
            tool.set_normal(arrays[Mesh.ARRAY_NORMAL][i])
            tool.add_vertex(arrays[Mesh.ARRAY_VERTEX][i]+entry[1])
    return tool.commit()

## One flat ribbon on the ground along the lane, on the side of the sign.
static func _paint(stop: Dictionary, ground: Callable, origin: Vector3) -> Mesh:
    var nose := Vector2(-sin(stop.yaw),-cos(stop.yaw))
    var side := Routes.side(stop)
    var tool := SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    tool.set_normal(Vector3.UP)
    for i in PAINT_STEPS+1:
        for edge: float in [-0.5,0.5]:
            var at: Vector2 = stop.park+side*(PAINT_SIDE+PAINT_WIDTH*edge)+nose*PAINT_LENGTH*(float(i)/PAINT_STEPS-0.5)
            tool.add_vertex(Vector3(at.x,ground.call(at.x,at.y)+PAINT_LIFT,at.y)-origin)
    for i in PAINT_STEPS:
        for corner: int in [0,2,1,1,2,3]:
            tool.add_index(i*2+corner)
    return tool.commit()
