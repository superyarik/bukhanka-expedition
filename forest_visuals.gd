extends Node3D
## The trees of the course. expedition_terrain.gd draws the random numbers, keeps scatter_spots and hands
## every standing tree here; the trees have no colliders.
## Every tree is in two batches: once in a far sector (a simple tree, big squares, few draw calls) and once
## in a near cell (branches, small squares, drawn only within reach). foliage.gdshader lets one of the
## two show, by the distance from the camera to the foot of the tree: nothing runs here in _process.
## --gfx-disable=forest gives the cones of 0.39.0 (forest_old.gd) in the same sectors instead.

const GraphicsProfile = preload("res://graphics_profile.gd")
const OldTrees = preload("res://forest_old.gd")
const MODELS := "res://art/forest/trees.glb" # made by art/tools/build_forest.py
const SHADER := "res://foliage.gdshader"
const LEAN := 0.045 # radians: the most that a tree stands off the vertical
const SPREAD := 0.31 # of the height: how far boughs reach from the foot, with the wind and the lean
const SPARE := 1.0 # metres added to the range of a near cell: no tree may miss its hand-over by rounding

var old_look := GraphicsProfile.disabled("forest")
var old_meshes: Dictionary = {} # "trunk", "pine", "stone" (a crown of a birch) -> Mesh, for the old look
var models: Dictionary = {}     # "fir_near", "fir_far", "birch_near", "birch_far" -> Mesh, for the new one
var material: Material
var trees: Array[Array] = [] # [kind, foot, height, yaw, tint, tint of the upper crown]
var sector_count := 0        # of the far trees, or of the old ones
var sector_m := GraphicsProfile.FOREST_SECTOR_M
var cell_m := GraphicsProfile.FOREST_CELL_M
var near_m := GraphicsProfile.FOREST_NEAR_M
var _committed := false

## `kind` is &"fir" or &"birch". Only a birch uses `tint_top`; transparent means the same as `tint`.
func add_tree(kind: StringName, p: Vector3, height: float, yaw: float, tint: Color, tint_top := Color.TRANSPARENT) -> void:
    trees.append([kind,p,height,yaw,tint,tint if tint_top == Color.TRANSPARENT else tint_top])

## Takes the sizes of the profile; trees already batched are batched again only if one changed.
func apply_profile(profile: Dictionary) -> void:
    var sizes := [float(profile.get("forest_sector_m",GraphicsProfile.FOREST_SECTOR_M)),
        float(profile.get("forest_cell_m",GraphicsProfile.FOREST_CELL_M)),float(profile.get("lod_near_m",GraphicsProfile.FOREST_NEAR_M))]
    if sizes == [sector_m,cell_m,near_m]:
        return
    sector_m = sizes[0]
    cell_m = sizes[1]
    near_m = sizes[2]
    if _committed:
        commit_sectors()

## How much snow lies, 0..1. The old trees never showed any.
func set_snow(amount: float) -> void:
    if not old_look:
        material.set_shader_parameter("snow_cover",amount)

## Batches all the trees, in place of the previous commit.
func commit_sectors() -> void:
    for node in get_children():
        remove_child(node)
        node.free()
    if old_look:
        _commit_old()
    else:
        _commit_new()
    _committed = true

## A near cell for the warm-up of the shaders: a far tree would draw nothing that close to the camera.
func warm_up_node() -> Node3D:
    for node in get_children():
        if "_near_" in node.name:
            return node
    return null

## [name, box in the world, foot of the tree] of the trunk and of the crown of every tree, as the near
## level draws them (the old look: of every piece). Tests read it: bus_stops.gd, taxi_access.gd.
func outline_boxes() -> Array:
    var boxes: Array = []
    if old_look:
        for tree in trees:
            for part: Array in OldTrees.parts(tree):
                boxes.append([part[0],part[1]*(old_meshes[part[0]] as Mesh).get_aabb(),tree[1]])
        return boxes
    _load_models()
    var shapes := {&"fir":_model_boxes(models.fir_near),&"birch":_model_boxes(models.birch_near)}
    for tree in trees:
        for name: String in shapes[tree[0]]:
            boxes.append([name,_stand(tree)*(shapes[tree[0]][name] as AABB),tree[1]])
    return boxes

## The boxes of the bark and of the leaves of a tree 1 high: only the leaves take the tint of the tree.
static func _model_boxes(mesh: Mesh) -> Dictionary:
    var arrays := mesh.surface_get_arrays(0)
    var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var boxes := {}
    for i in places.size():
        var name := "crown" if arrays[Mesh.ARRAY_COLOR][i].a > 0.0 else "trunk"
        boxes[name] = boxes[name].expand(places[i]) if boxes.has(name) else AABB(places[i],Vector3.ZERO)
    return boxes

func _commit_new() -> void:
    _load_models()
    material.set_shader_parameter("hand_over",near_m)
    var batches := {} # [kind, is near, square] -> [[instance data], [tree]]
    for tree in trees:
        var data := _instance(tree)
        for near: bool in [false,true]:
            var key := [tree[0],near,_square(tree[1],cell_m if near else sector_m)]
            if not batches.has(key): batches[key] = [PackedFloat32Array(),[]]
            batches[key][0].append_array(data)
            batches[key][1].append(tree)
    var sectors := {}
    for key: Array in batches:
        var square: Vector2i = key[2]
        var node := _add_batch("%s_%s_%d_%d" % [key[0],"near" if key[1] else "far",square.x,square.y],
            models["%s_%s" % [key[0],"near" if key[1] else "far"]],batches[key][0],true)
        var box := _box_of(batches[key][1])
        node.multimesh.custom_aabb = box
        if key[1]:
            # The engine measures to the middle of the box: far enough for the tree furthest from it.
            var reach := 0.0
            for tree: Array in batches[key][1]:
                reach = maxf(reach,box.get_center().distance_to(tree[1]))
            node.visibility_range_end = near_m+reach+SPARE
        else:
            sectors[square] = true
    sector_count = sectors.size()

func _load_models() -> void:
    if not models.is_empty():
        return
    var scene: Node = (load(MODELS) as PackedScene).instantiate()
    for part: MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
        models[String(part.name)] = part.mesh
    scene.free()
    material = ShaderMaterial.new()
    material.shader = load(SHADER)

## 12 floats of the transform by rows, white, then the tint of the tree and its phase in the wind.
## The white is not idle: with custom data alone the Compatibility renderer (4.8) multiplies COLOR
## by whatever it finds. In the memory of the GPU the two take the same room as one.
func _instance(tree: Array) -> PackedFloat32Array:
    var t := _stand(tree)
    var tint: Color = tree[4].lerp(tree[5],0.5) # one crown now, between the tints of the two old ones
    return PackedFloat32Array([
        t.basis.x.x,t.basis.y.x,t.basis.z.x,t.origin.x,
        t.basis.x.y,t.basis.y.y,t.basis.z.y,t.origin.y,
        t.basis.x.z,t.basis.y.z,t.basis.z.z,t.origin.z,
        1.0,1.0,1.0,1.0,tint.r,tint.g,tint.b,_chance(tree,0)])

## Foot, height and turn of the terrain, and a small lean of the tree's own.
static func _stand(tree: Array) -> Transform3D:
    var way := _chance(tree,1)*TAU
    var lean := Basis(Vector3(cos(way),0.0,sin(way)),LEAN*sqrt(_chance(tree,2)))
    return Transform3D(lean*Basis(Vector3.UP,tree[3]).scaled_local(Vector3.ONE*float(tree[2])),tree[1])

## 0..1, always the same for a tree: the random numbers of the terrain are not touched.
static func _chance(tree: Array, salt: int) -> float:
    var p: Vector3 = tree[1]
    return (hash(Vector4i(roundi(p.x*1000.0),roundi(p.z*1000.0),salt,int(tree[0] == &"birch")))&0xffff)/65535.0

static func _square(p: Vector3, size: float) -> Vector2i:
    return Vector2i(floori(p.x/size),floori(p.z/size))

## Holds the trees with the wind in them; the engine would measure them at rest.
static func _box_of(standing: Array) -> AABB:
    var box := AABB(standing[0][1],Vector3.ZERO)
    for tree: Array in standing:
        var h: float = tree[2]
        box = box.merge(AABB(tree[1]-Vector3(SPREAD,0.05,SPREAD)*h,Vector3(SPREAD*2.0,1.2,SPREAD*2.0)*h))
    return box

func _commit_old() -> void:
    var batches := {} # [mesh, sector] -> instance data
    var sectors := {}
    for tree in trees:
        var sector := _square(tree[1],sector_m)
        sectors[sector] = true
        for part: Array in OldTrees.parts(tree):
            var key := [part[0],sector]
            var t: Transform3D = part[1]
            var c: Color = part[2]
            if not batches.has(key): batches[key] = PackedFloat32Array()
            batches[key].append_array(PackedFloat32Array([
                t.basis.x.x,t.basis.y.x,t.basis.z.x,t.origin.x,
                t.basis.x.y,t.basis.y.y,t.basis.z.y,t.origin.y,
                t.basis.x.z,t.basis.y.z,t.basis.z.z,t.origin.z,
                c.r,c.g,c.b,c.a]))
    for key: Array in batches:
        _add_batch("%s_%d_%d" % [key[0],key[1].x,key[1].y],old_meshes[key[0]],batches[key],false)
    sector_count = sectors.size()

## The instances go in as one buffer: unlike the calls for one instance, it also stays readable in
## --headless, for tests/gfx_forest.gd. An old piece has a colour (16 floats), a new tree its own
## data after it (20), because its bark takes no tint.
func _add_batch(title: String, mesh: Mesh, buffer: PackedFloat32Array, own_data: bool) -> MultiMeshInstance3D:
    var mm := MultiMesh.new()
    mm.transform_format = MultiMesh.TRANSFORM_3D
    mm.use_colors = true
    mm.use_custom_data = own_data
    mm.mesh = mesh
    mm.instance_count = buffer.size()/(20 if own_data else 16)
    mm.buffer = buffer
    var node := MultiMeshInstance3D.new()
    node.name = title
    node.multimesh = mm
    node.material_override = material
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(node)
    return node
