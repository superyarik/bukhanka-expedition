extends RefCounted
## Variant styling is per instance: the normal vehicle, garage display cars and
## their independent door/wheel surfaces never share a mutable paint override.
const MobileQuality = preload("res://mobile_quality.gd")
const STOCK_WHEEL = preload("res://art/van_wheel.glb")
## A van that stands in a garage: one mesh of four surfaces with the door, the wipers, the lamps and the wheels in it.
const PARKED = preload("res://art/van_parked.glb")
const STANDS := 0.485 # the floor is this far under its origin, as under that of the driven van at rest
const PAINT := ["olive"]
const TINT := [Color.WHITE, Color("#b6bbc3"), Color("#ef641d"), Color("#9fc4ac")]
const RIMS := [Color.WHITE, Color("#8f979d"), Color("#7b8083"), Color("#e8e9df")]
const BICOLOR_GREEN := Color("#9ac2a8")
const BICOLOR_WHITE := Color("#f1f0e5")
const GEAR_NAME := "FleetGear"
static var mint_texture: ImageTexture
static var kit := {} # the meshes of the orange van's kit, see _build_kit()

static func decorate(body: Node3D, wheel_visuals: Array[Node3D], door: Node3D, variant: int) -> Node3D:
    if not is_instance_valid(body):
        return null
    variant = clampi(variant, 0, 3)
    _paint_tree(body, variant)
    if is_instance_valid(door):
        _paint_tree(door, variant)
    for wheel in wheel_visuals:
        if is_instance_valid(wheel):
            _paint_tree(wheel, variant)
    var gear := body.get_node_or_null(GEAR_NAME) as Node3D
    if gear == null and variant != 2:
        return null
    if gear == null:
        gear = _make_expedition()
        body.add_child(gear)
    gear.visible = variant == 2
    if gear.visible:
        transform_gear(gear, 0.0, 0.0)
    return gear

static func parked_van() -> Node3D:
    var art := PARKED.instantiate() as Node3D
    for part in _mesh_children(art):
        part.mesh.set_meta("fleet_prepared",true) # build_van.py has laid its paint out by height already
    return art

## On a phone the kit of a parked van goes out of sight together with the van, not before it as its own size would
## have it, and casts no shadow, as all small things there.
static func decorate_parked(art: Node3D, variant: int) -> void:
    var gear := decorate(art,[],null,variant)
    if gear == null or not MobileQuality.wanted():
        return
    var size := MobileQuality.extent(_mesh_children(art)[0])
    for part in _mesh_children(gear):
        MobileQuality.limit_range(part,size)
        part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func _paint_tree(root: Node3D, variant: int) -> void:
    for part in _mesh_children(root):
        _paint_mesh(part, variant)

static func _paint_mesh(node: MeshInstance3D, variant: int) -> void:
    if not node.mesh:
        return
    if variant == 3:
        _height_uv(node)
    for i in node.mesh.get_surface_count():
        var stock := node.mesh.surface_get_material(i) as StandardMaterial3D
        if stock == null:
            continue
        var is_rim := stock.resource_name == "rim"
        if not is_rim and not stock.resource_name in PAINT:
            continue
        var paint := node.get_surface_override_material(i) as StandardMaterial3D
        if paint == null or paint == stock:
            paint = stock.duplicate() as StandardMaterial3D
            node.set_surface_override_material(i, paint)
        paint.albedo_color = stock.albedo_color
        paint.albedo_texture = stock.albedo_texture
        paint.metallic = stock.metallic
        paint.roughness = stock.roughness
        paint.texture_filter = stock.texture_filter
        if variant == 0:
            continue
        if is_rim:
            paint.albedo_color = RIMS[variant]
            paint.metallic = 0.27 if variant == 3 else 0.43
            paint.roughness = 0.39
        elif variant == 3:
            paint.albedo_color = Color.WHITE
            paint.albedo_texture = _mint_texture()
            # The stock filter stays: a filter of its own is a shader of its own, seconds on a weak phone
            # for each body it paints. The texture has no mipmaps, so the two colours meet within 8 mm.
            paint.roughness = 0.37
        else:
            paint.albedo_color = TINT[variant]
            paint.metallic = 0.24 if variant == 1 else 0.06
            paint.roughness = 0.34 if variant == 1 else 0.40

static func _mint_texture() -> ImageTexture:
    if mint_texture != null:
        return mint_texture
    var pattern := Image.create_empty(4, 256, false, Image.FORMAT_RGBA8)
    for y in 256:
        for x in 4:
            pattern.set_pixel(x, y, BICOLOR_WHITE if y>=123 else BICOLOR_GREEN)
    mint_texture = ImageTexture.create_from_image(pattern)
    return mint_texture

## The mesh of a body part with its paint laid out by height, for the van of two colours; null if there is no paint on it.
## Made once and kept with the mesh. Done while the world is built, no frame is late at the first change to Mint.
static func height_mesh(source: ArrayMesh) -> ArrayMesh:
    if source.has_meta("fleet_height_mesh"):
        return source.get_meta("fleet_height_mesh")
    if not range(source.get_surface_count()).any(func(i: int) -> bool:
        var coat := source.surface_get_material(i)
        return coat != null and coat.resource_name in PAINT):
        return null
    var prepared := ArrayMesh.new()
    prepared.resource_name = source.resource_name
    for i in source.get_surface_count():
        var data := RenderingServer.mesh_get_surface(source.get_rid(),i)
        var arrays := source.surface_get_arrays(i)
        var material := source.surface_get_material(i)
        if material and material.resource_name in PAINT:
            var uv := PackedVector2Array()
            for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
                uv.append(Vector2(0.5, clampf(p.y*0.5, 0.005, 0.995)))
            arrays[Mesh.ARRAY_TEX_UV] = uv
        var levels := {} # the automatic ones of the import, or the van is drawn in full far away too
        for level: Dictionary in data.get("lods",[]):
            var bytes: PackedByteArray = level.index_data
            if data.vertex_count > 65536:
                levels[level.edge_length] = bytes.to_int32_array()
                continue
            var order := PackedInt32Array()
            order.resize(bytes.size()/2)
            for k in order.size():
                order[k] = bytes.decode_u16(k*2)
            levels[level.edge_length] = order
        prepared.add_surface_from_arrays(source.surface_get_primitive_type(i),arrays,[],levels)
        prepared.surface_set_material(i,material)
        prepared.surface_set_name(i,source.surface_get_name(i))
    prepared.set_meta("fleet_prepared",true)
    source.set_meta("fleet_height_mesh",prepared)
    return prepared

static func _height_uv(node: MeshInstance3D) -> void:
    var source := node.mesh as ArrayMesh
    if source == null or source.has_meta("fleet_prepared"):
        return
    var prepared := height_mesh(source)
    if prepared == null:
        return
    # Replacing a mesh may resize the surface override list on some Godot builds.
    # Preserve the signal, transparent-window and grime instances before doing it.
    var overrides: Array[Material] = []
    for i in source.get_surface_count():
        overrides.append(node.get_surface_override_material(i))
    node.mesh = prepared
    for i in overrides.size():
        if overrides[i]:
            node.set_surface_override_material(i,overrides[i])

static func transform_gear(gear: Node3D, flight_blend: float, drift_blend: float) -> void:
    if not is_instance_valid(gear) or not gear.visible:
        return
    var rack := gear.get_node("RoofRack") as Node3D
    var bumper := gear.get_node("FrontBullbar") as Node3D
    var carrier := gear.get_node("RearCarrier") as Node3D
    var ladder := carrier.get_node("RearLadder") as Node3D
    var f := clampf(flight_blend,0.0,1.0)
    var d := clampf(drift_blend,0.0,1.0)
    var retract := maxf(f,d)
    # Slide the basket forward in drift to clear the wing even during transition.
    rack.position = Vector3(0,lerpf(1.674,1.663,retract),lerpf(0.0,-0.27,smoothstep(0.0,0.70,d)))
    rack.scale = Vector3(lerpf(1.0,0.9,f),lerpf(1.0,0.50,retract),lerpf(1.0,0.66,d))
    # Lift the undertray out of the splitter's stroke. Lower bars stay outside
    # the light cones; there is never a pole across either main headlight.
    bumper.position = Vector3(0,lerpf(0.28,0.54,smoothstep(0.0,0.30,d)),lerpf(-2.15,-2.09,f))
    bumper.scale = Vector3(1,lerpf(1.0,0.76,f),lerpf(1.0,0.87,retract))
    # Tuck the spare against the rear carrier but above the flight nozzles.
    carrier.position = Vector3(0,lerpf(0.0,0.13,f),lerpf(2.12,2.095,f))
    carrier.scale = Vector3(1,lerpf(1.0,0.95,d),lerpf(1.0,0.78,f))
    ladder.position.x = 0.12*d
    ladder.scale.y = lerpf(1.0,0.86,d)

static func _make_expedition() -> Node3D:
    if kit.is_empty():
        _build_kit()
    var root := Node3D.new()
    root.name = GEAR_NAME
    _part(root,"RoofRack",Vector3(0,1.674,0),kit.rack)
    _part(root,"FrontBullbar",Vector3(0,0.28,-2.15),kit.guard)
    var rear := _part(root,"RearCarrier",Vector3(0,0,2.12),kit.carrier)
    var wheel := _part(rear,"RearSpare",Vector3(0.02,0.86,0.18),kit.spare).get_child(0) as MeshInstance3D
    wheel.rotate_y(PI*0.5)
    wheel.scale = Vector3(1.0,0.97,0.97)
    _part(rear,"RearLadder",Vector3.ZERO,kit.ladder)
    return root

## The meshes of the kit, made once and shared by all vans: one for each group that moves, with one surface for each
## material.
static func _build_kit() -> void:
    var steel := _material(Color("#242932"),0.59,0.42)
    var dark := _material(Color("#1b1d21"),0.29,0.55)
    var gray := _material(Color("#5a6062"),0.66,0.38)
    var orange := _material(Color("#be5432"),0.32,0.37)
    var rack := Metalwork.new()
    for height in [0.09,0.24]:
        var y: float = height
        rack.tube(PackedVector3Array([
            Vector3(-0.74,y,-1.47),Vector3(-0.63,y,-1.61),Vector3(0.63,y,-1.61),Vector3(0.74,y,-1.47),
            Vector3(0.74,y,1.47),Vector3(0.63,y,1.61),Vector3(-0.63,y,1.61),Vector3(-0.74,y,1.47),Vector3(-0.74,y,-1.47)]),0.020,steel)
    for x in [-0.73,0.73]:
        for z in [-1.22,-0.38,0.40,1.25]:
            rack.box(Vector3(x,-0.016,z),Vector3(0.13,0.047,0.18),dark)
            rack.tube([Vector3(x,-0.025,z),Vector3(x,0.24,z)],0.018,steel)
            rack.box(Vector3(x,0.161,z),Vector3(0.046,0.15,0.07),dark)
    for i in 12:
        var z := lerpf(-1.45,1.45,float(i)/11.0)
        rack.box(Vector3(0,0.083,z),Vector3(1.43,0.027,0.052),dark)
    for x in [-0.44,0.0,0.44]:
        rack.tube([Vector3(x,0.075,-1.55),Vector3(x,0.075,1.55)],0.015,steel,true)
    kit.rack = rack.mesh()
    var guard := Metalwork.new()
    guard.box(Vector3(0,-0.055,-0.045),Vector3(1.99,0.145,0.28),dark)
    guard.box(Vector3(0,0.019,-0.090),Vector3(1.92,0.047,0.30),steel)
    guard.tube([Vector3(-0.91,0.0,-0.10),Vector3(-0.91,0.49,-0.10),
        Vector3(-0.87,0.588,-0.10),Vector3(-0.78,0.616,-0.10),Vector3(0.78,0.616,-0.10),
        Vector3(0.87,0.588,-0.10),Vector3(0.91,0.49,-0.10),Vector3(0.91,0.0,-0.10)],0.033,steel)
    for x in [-0.37,0.37]:
        guard.tube([Vector3(x,0.0,-0.142),Vector3(x,0.58,-0.116)],0.026,steel,true)
        guard.box(Vector3(x,0.21,-0.148),Vector3(0.048,0.35,0.066),dark)
    for y in [0.18,0.31]:
        guard.tube([Vector3(-0.36,y,-0.151),Vector3(0.36,y,-0.151)],0.025,steel)
    for x in [-0.22,-0.11,0,0.11,0.22]:
        guard.tube([Vector3(x,0.17,-0.153),Vector3(x,0.315,-0.153)],0.014,dark)
    guard.box(Vector3(0,0.109,-0.175),Vector3(0.39,0.11,0.116),dark)
    guard.tube([Vector3(-0.11,0.105,-0.246),Vector3(0.11,0.105,-0.246)],0.023,gray,true)
    for x in [-0.57,0.57]:
        guard.box(Vector3(x,-0.113,-0.127),Vector3(0.112,0.077,0.068),orange)
    kit.guard = guard.mesh()
    var rear := Metalwork.new()
    rear.box(Vector3(0,0.295,0.02),Vector3(1.88,0.14,0.19),dark) # on the bumper, over the fog lamp
    # The spare wheel hangs clear of the reversing lamp on the left door.
    rear.tube([Vector3(0.44,0.35,0.034),Vector3(0.01,0.71,0.074)],0.024,steel)
    rear.tube([Vector3(0.02,0.36,0.045),Vector3(0.02,0.80,0.082)],0.038,steel)
    rear.box(Vector3(0.01,0.823,0.10),Vector3(0.34,0.22,0.105),dark)
    kit.carrier = rear.mesh()
    var ladder := Metalwork.new()
    for x in [0.57,0.81]:
        ladder.tube([Vector3(x,0.37,0.075),Vector3(x,1.58,0.075),Vector3(x,1.90,-0.48)],0.023,steel,true)
    for y in [0.44,0.66,0.88,1.10,1.32,1.54]:
        ladder.tube([Vector3(0.57,y,0.074),Vector3(0.81,y,0.074)],0.020,steel)
    kit.ladder = ladder.mesh()
    var stock := STOCK_WHEEL.instantiate() as Node3D
    kit.spare = _mesh_children(stock)[0].mesh.duplicate()
    stock.free()
    for i in kit.spare.get_surface_count():
        var coat := kit.spare.surface_get_material(i).duplicate() as StandardMaterial3D
        if coat.resource_name == "rim":
            coat.albedo_color = RIMS[2]
        coat.resource_name = "fleet_gear"
        kit.spare.surface_set_material(i,coat)

static func _mesh_children(root: Node3D) -> Array[MeshInstance3D]:
    var out: Array[MeshInstance3D] = []
    if root is MeshInstance3D:
        out.append(root)
    for node in root.find_children("*","MeshInstance3D",true,false):
        out.append(node)
    return out

static func _material(c: Color,metal: float,rough: float) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = c
    material.metallic = metal
    material.roughness = rough
    material.resource_name = "fleet_gear"
    return material

static func _part(root: Node3D,n: String,p: Vector3,mesh: Mesh) -> Node3D:
    var node := Node3D.new()
    node.name = n
    node.position = p
    root.add_child(node)
    var item := MeshInstance3D.new()
    item.name = "Mesh"
    item.mesh = mesh
    node.add_child(item)
    return node

## Boxes and tubes that become one mesh, one surface for each material.
class Metalwork:
    const SIDES := 8
    var parts := {} # material -> [points, normals, indices]

    func _arrays(mat: StandardMaterial3D) -> Array:
        if not parts.has(mat):
            parts[mat] = [PackedVector3Array(),PackedVector3Array(),PackedInt32Array()]
        return parts[mat]

    func box(p: Vector3,size: Vector3,mat: StandardMaterial3D) -> void:
        var to := _arrays(mat)
        for axis in 3:
            for way: float in [-1.0,1.0]:
                var n := Vector3.ZERO
                n[axis] = way
                var u := Vector3.ZERO
                u[(axis+1)%3] = 1.0
                var v := n.cross(u)
                var first: int = to[0].size()
                for corner: Vector2 in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,1),Vector2(1,-1)]:
                    to[0].append(p+(n+u*corner.x+v*corner.y)*size*0.5)
                    to[1].append(n)
                to[2].append_array([first,first+1,first+2,first,first+2,first+3])

    ## A tube with eight sides along a line, mitred where it bends. `ends` closes it: for an end that stands free.
    func tube(line: PackedVector3Array,r: float,mat: StandardMaterial3D,ends := false) -> void:
        var to := _arrays(mat)
        var closed := line[0].is_equal_approx(line[-1])
        var last := line.size()-2
        for k in last+1:
            var way := (line[k+1]-line[k]).normalized()
            var turn := Quaternion(Vector3.UP,way)
            var before := line[k]-line[k-1] if k>0 else line[last+1]-line[last] if closed else way
            var after := line[k+2]-line[k+1] if k<last else line[1]-line[0] if closed else way
            var first: int = to[0].size()
            for end: Array in [[line[k],before],[line[k+1],after]]:
                var cut: Vector3 = way+end[1].normalized() # across the mitre
                for i in SIDES:
                    var out := turn*Vector3(sin(TAU*i/SIDES),0,cos(TAU*i/SIDES))
                    to[0].append(end[0]+out*r-way*(r*out.dot(cut)/way.dot(cut)))
                    to[1].append(out)
            for i in SIDES:
                var next := (i+1)%SIDES
                to[2].append_array([first+i,first+SIDES+i,first+next,first+next,first+SIDES+i,first+SIDES+next])
            if ends and k==0:
                _cap(to,first,-way,false)
            if ends and k==last:
                _cap(to,first+SIDES,way,true)

    func _cap(to: Array,ring: int,way: Vector3,forward: bool) -> void:
        var first: int = to[0].size()
        for i in SIDES:
            to[0].append(to[0][ring+i])
            to[1].append(way)
        for i in range(1,SIDES-1):
            to[2].append_array([first,first+i+1,first+i] if forward else [first,first+i,first+i+1])

    func mesh() -> ArrayMesh:
        var made := ArrayMesh.new()
        for mat: StandardMaterial3D in parts:
            var arrays := []
            arrays.resize(Mesh.ARRAY_MAX)
            arrays[Mesh.ARRAY_VERTEX] = parts[mat][0]
            arrays[Mesh.ARRAY_NORMAL] = parts[mat][1]
            arrays[Mesh.ARRAY_INDEX] = parts[mat][2]
            made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
            made.surface_set_material(made.get_surface_count()-1,mat)
        return made
