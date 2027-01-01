extends Node3D
## The trees of the course. expedition_terrain.gd draws the random numbers, keeps scatter_spots and hands
## every standing tree here; the trees have no colliders.
## A tree has levels: on a phone "near" (branches) and "far" (cones), on a PC "full" and "sparse" with cards
## from an atlas before them. Every tree is once in a batch of every level, a square of the ground that
## the engine draws only within reach. The shaders let one level of a tree show, by the distance from the
## camera to its foot: nothing runs here in _process.
## --gfx-disable=forest gives the cones of 0.39.0 (forest_old.gd) in the far sectors instead.

const GraphicsProfile = preload("res://graphics_profile.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const OldTrees = preload("res://forest_old.gd")
const MODELS := "res://art/forest/trees.glb" # made by art/tools/build_forest.py
const SHADER := "res://foliage.gdshader"
# Of a PC only, not even in the packages of a phone and of a browser: never preload them.
const CARD_MODELS := "res://art/forest/trees_pc.glb" # made by art/tools/build_forest_pc.py
const ATLAS := "res://art/forest/foliage_1024.png"   # made by art/tools/build_foliage.py
const CARD_SHADER := "res://foliage_cards.gdshader"
const LEAN := 0.045 # radians: the most that a tree stands off the vertical
# The room of a tree, in heights of it, with the wind and the lean: sideways, up and down from its foot.
const SPREAD := 0.34
const TOP := 1.17
const UNDER := 0.06
const SPARE := 1.0 # metres added to the range of a batch: no tree may miss its hand-over by rounding
const EVER := 1.0e6 # metres: the end of the last level
const WIND_SHARE := 0.7 # of the way to the opaque trees of a PC, or to the cones of a phone: further away no tree moves

var old_look := GraphicsProfile.disabled("forest")
var old_meshes: Dictionary = {} # "trunk", "pine", "stone" (a crown of a birch) -> Mesh, for the old look
var material: Material          # of the old look
var models: Dictionary = {}     # "fir_near", "birch_far", ... (kind and level) -> Mesh, for the new look
var levels: Array[Dictionary] = [] # from the camera outwards: name, from, to, cell (metres), cards, material
var trees: Array[Array] = [] # [kind, foot, height, yaw, tint, tint of the upper crown]
var sector_count := 0        # of the far trees, or of the old ones
var sector_m := GraphicsProfile.FOREST_SECTOR_M
var cell_m := GraphicsProfile.FOREST_CELL_M
var detail := false # trees of cards
var near_m := GraphicsProfile.FOREST_NEAR_M
var mid_m := 0.0 # these two only with the cards
var far_m := 0.0
var _snow := 0.0
var _committed := false
var _fresh: Array[Node] = [] # batches that wait for the last of them

## `kind` is &"fir" or &"birch". Only a birch uses `tint_top`; transparent means the same as `tint`.
func add_tree(kind: StringName, p: Vector3, height: float, yaw: float, tint: Color, tint_top := Color.TRANSPARENT) -> void:
    trees.append([kind,p,height,yaw,tint,tint if tint_top == Color.TRANSPARENT else tint_top])

## Takes the levels and sizes of the profile; trees already batched are batched again only if one changed.
## With `pause` (see commit_sectors) it takes many frames and has to be awaited.
func apply_profile(profile: Dictionary, pause := Callable()) -> void:
    var was := [detail,sector_m,cell_m,near_m,mid_m,far_m]
    detail = profile.get("forest_detail",false)
    sector_m = profile.get("forest_sector_m",GraphicsProfile.FOREST_SECTOR_M)
    cell_m = profile.get("forest_cell_m",GraphicsProfile.FOREST_CELL_M)
    near_m = profile.get("lod_near_m",GraphicsProfile.FOREST_NEAR_M)
    mid_m = profile.get("lod_mid_m",0.0)
    far_m = profile.get("lod_far_m",0.0)
    if was == [detail,sector_m,cell_m,near_m,mid_m,far_m]:
        return
    if not _committed:
        levels = []
        models = {}
    elif not (old_look and was[1] == sector_m): # the old trees know of the sectors only
        await commit_sectors(pause)

## How much snow lies, 0..1. The old trees never showed any.
func set_snow(amount: float) -> void:
    _snow = amount
    for level in levels:
        level.material.set_shader_parameter("snow_cover",amount)

## Batches all the trees, in place of the previous commit. `pause` is a coroutine that waits for the next frame
## when this one has had enough: the new batches are built beside the old ones, and there is never a picture
## without trees. Without it all is done at once.
func commit_sectors(pause := Callable()) -> void:
    if old_look:
        _commit_old()
    else:
        await _commit_new(pause)
    for node in get_children():
        remove_child(node)
        node.free()
    for node in _fresh:
        add_child(node)
    _fresh = []
    _committed = true

func _notification(what: int) -> void:
    if what == NOTIFICATION_PREDELETE: # the game ends in the middle of a change
        for node in _fresh:
            node.free()

## One tree for every shader, for the warm-up. A sample is drawn metres from the camera, where most levels
## would draw nothing: these materials draw at any distance. The caller frees the node.
func warm_up_samples() -> Node3D:
    var samples := Node3D.new()
    var shaders := {}
    for level in levels:
        if shaders.has(level.material.shader):
            continue
        shaders[level.material.shader] = true
        var sample := _batch(models["fir_"+level.name],_instance([&"fir",Vector3.ZERO,1.0,0.0,Color.WHITE,Color.WHITE]),true)
        sample.material_override = level.material.duplicate()
        sample.material_override.set_shader_parameter("level_from",0.0)
        sample.material_override.set_shader_parameter("level_to",EVER)
        samples.add_child(sample)
    return samples

## [name, box in the world, foot of the tree] of the trunk and of the crown of every tree, as the level
## next to the camera draws them (the old look: of every piece). Tests read it: bus_stops.gd, taxi_access.gd.
func outline_boxes() -> Array:
    var boxes: Array = []
    if old_look:
        for tree in trees:
            for part: Array in OldTrees.parts(tree):
                boxes.append([part[0],part[1]*(old_meshes[part[0]] as Mesh).get_aabb(),tree[1]])
        return boxes
    if levels.is_empty():
        levels = _levels()
        models = _models_of(levels)
    var nearest: String = levels[0].name
    var shapes := {&"fir":_model_boxes(models["fir_"+nearest]),&"birch":_model_boxes(models["birch_"+nearest])}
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

func _commit_new(pause: Callable) -> void:
    # The trees in the picture keep their own levels, and with them the snow, until these take their place.
    var next := _levels()
    var shapes := _models_of(next)
    var data: Array[PackedFloat32Array] = []
    for tree in trees:
        data.append(_instance(tree))
        if pause.is_valid():
            await pause.call()
    for level in next:
        var batches := {} # [kind, square] -> [[instance data], [tree]]
        for i in trees.size():
            var key := [trees[i][0],_square(trees[i][1],level.cell)]
            if not batches.has(key): batches[key] = [PackedFloat32Array(),[]]
            batches[key][0].append_array(data[i])
            batches[key][1].append(trees[i])
            if pause.is_valid():
                await pause.call()
        for key: Array in batches:
            var model := "%s_%s" % [key[0],level.name]
            var node := _add_batch("%s_%d_%d" % [model,key[1].x,key[1].y],shapes[model],batches[key][0],true)
            node.material_override = level.material
            var box := _box_of(batches[key][1])
            node.multimesh.custom_aabb = box
            # The engine measures to the middle of the box: far enough for the tree furthest from it.
            var reach := SPARE
            for tree: Array in batches[key][1]:
                reach = maxf(reach,box.get_center().distance_to(tree[1])+SPARE)
            node.visibility_range_begin = maxf(level.from-reach,0.0)
            node.visibility_range_end = 0.0 if level.to == EVER else level.to+reach
            if pause.is_valid():
                await pause.call()
    var sectors := {}
    for tree in trees:
        sectors[_square(tree[1],sector_m)] = true
    sector_count = sectors.size()
    # The old materials, and with them the picture and the meshes of a PC, go when nothing draws them.
    levels = next
    models = shapes
    set_snow(_snow)

## What the trees of a profile are made of.
static func files(profile: Dictionary) -> PackedStringArray:
    return [CARD_MODELS,MODELS,CARD_SHADER,ATLAS,SHADER] if profile.forest_detail else [MODELS,SHADER]

## Loads what the levels need, and only that: a phone and a browser never load the trees of a PC. Gives every level
## its material and returns the meshes.
func _models_of(next: Array[Dictionary]) -> Dictionary:
    var shapes := {}
    for file: String in [CARD_MODELS,MODELS] if detail else [MODELS]:
        var scene: Node = (load(file) as PackedScene).instantiate()
        for part: MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
            shapes[String(part.name)] = part.mesh
        scene.free()
    for level in next:
        var material_ := ShaderMaterial.new()
        material_.shader = load(CARD_SHADER if level.cards else SHADER)
        if level.cards:
            material_.set_shader_parameter("atlas",load(ATLAS))
        material_.set_shader_parameter("level_from",level.from)
        material_.set_shader_parameter("level_to",level.to)
        material_.set_shader_parameter("wind_to",WIND_SHARE*(mid_m if detail else near_m))
        material_.set_shader_parameter("snow_cover",_snow)
        level.material = material_
    return shapes

## The levels from the camera outwards. Each draws the trees from its first distance up to its second,
## where the next one starts: foliage.gdshaderinc decides by the same two numbers.
func _levels() -> Array[Dictionary]:
    if not detail:
        return [{"name":"near","from":0.0,"to":near_m,"cell":cell_m,"cards":false},
            {"name":"far","from":near_m,"to":EVER,"cell":sector_m,"cards":false}]
    return [{"name":"full","from":0.0,"to":near_m,"cell":cell_m,"cards":true},
        {"name":"sparse","from":near_m,"to":mid_m,"cell":sector_m,"cards":true},
        {"name":"near","from":mid_m,"to":far_m,"cell":sector_m,"cards":false},
        {"name":"far","from":far_m,"to":EVER,"cell":sector_m,"cards":false}]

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
        box = box.merge(AABB(tree[1]-Vector3(SPREAD,UNDER,SPREAD)*h,Vector3(SPREAD*2.0,TOP+UNDER,SPREAD*2.0)*h))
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

func _add_batch(title: String, mesh: Mesh, buffer: PackedFloat32Array, own_data: bool) -> MultiMeshInstance3D:
    var node := _batch(mesh,buffer,own_data)
    node.name = title
    node.material_override = material
    _fresh.append(node)
    return node

## The instances go in as one buffer: unlike the calls for one instance, it also stays readable in
## --headless, for tests/gfx_forest.gd. An old piece has a colour (16 floats), a new tree its own
## data after it (20), because its bark takes no tint.
static func _batch(mesh: Mesh, buffer: PackedFloat32Array, own_data: bool) -> MultiMeshInstance3D:
    var mm := MultiMesh.new()
    mm.transform_format = MultiMesh.TRANSFORM_3D
    mm.use_colors = true
    mm.use_custom_data = own_data
    mm.mesh = mesh
    mm.instance_count = buffer.size()/(20 if own_data else 16)
    mm.buffer = buffer
    var node := MultiMeshInstance3D.new()
    node.multimesh = mm
    node.layers = MobileQuality.OUTDOORS # also of what another profile plants anew
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    return node
