extends Node3D
## The trees of the course, batched by square sectors so that the camera can cull the ones behind
## the edges of the picture. expedition_terrain.gd draws the random numbers, keeps scatter_spots and
## hands every standing tree here; the trees have no colliders.

const GraphicsProfile = preload("res://graphics_profile.gd")

var meshes: Dictionary = {}  # "trunk", "pine", "stone" (a crown of a birch) -> Mesh
var material: Material
var trees: Array[Array] = [] # [kind, foot, height, yaw, tint, tint of the upper crown]
var sector_count := 0
var sector_m := GraphicsProfile.FOREST_SECTOR_M
var _committed := false

## `kind` is &"fir" or &"birch". Only a birch uses `tint_top`; transparent means the same as `tint`.
func add_tree(kind: StringName, p: Vector3, height: float, yaw: float, tint: Color, tint_top := Color.TRANSPARENT) -> void:
    trees.append([kind,p,height,yaw,tint,tint if tint_top == Color.TRANSPARENT else tint_top])

## Where a crown of a birch (0 the lower, 1 the upper) stands from the foot of the tree.
static func crown_offset(height: float, layer: int) -> Vector3:
    var f := float(layer)
    return Vector3(-height*0.09+f*height*0.15,height*(0.73+f*0.16),height*0.035)

## Takes the sector size of the profile; trees already batched are batched again only if it changed.
func apply_profile(profile: Dictionary) -> void:
    var size := float(profile.get("forest_sector_m",GraphicsProfile.FOREST_SECTOR_M))
    if size == sector_m:
        return
    sector_m = size
    if _committed:
        commit_sectors()

## One MultiMesh per sector and mesh, in place of those of the previous commit.
func commit_sectors() -> void:
    for node in get_children():
        remove_child(node)
        node.free()
    var batches := {} # [mesh, sector] -> Array of [Transform3D, Color]
    var sectors := {}
    for tree in trees:
        var p: Vector3 = tree[1]
        var sector := Vector2i(floori(p.x/sector_m),floori(p.z/sector_m))
        sectors[sector] = true
        for part: Array in _parts(tree):
            var key := [part[0],sector]
            if not batches.has(key): batches[key] = []
            batches[key].append([part[1],part[2]])
    for key: Array in batches:
        _add_batch(key[0],key[1],batches[key])
    sector_count = sectors.size()
    _committed = true

## [mesh, transform, colour] of every piece of every tree, batched or not yet. The clearance checks
## of tests/bus_stops.gd and tests/taxi_access.gd read the trees here.
func all_parts() -> Array:
    var parts: Array = []
    for tree in trees:
        parts.append_array(_parts(tree))
    return parts

## [mesh, transform, colour] of every piece of a tree.
func _parts(tree: Array) -> Array:
    var kind: StringName = tree[0]
    var p: Vector3 = tree[1]
    var h: float = tree[2]
    var yaw: float = tree[3]
    var tint: Color = tree[4]
    var parts: Array = []
    if kind == &"fir":
        parts.append(_part("trunk",p+Vector3.UP*h*0.18,Vector3(h*0.067,h*0.37,h*0.067),Color("#544331"),yaw))
        for i: int in range(3):
            var f := float(i)
            var width := h*(0.49-f*0.12)
            parts.append(_part("pine",p+Vector3.UP*h*(0.46+f*0.19),Vector3(width,h*0.42,width),tint.lightened(f*0.075),yaw+f*0.35))
    else:
        parts.append(_part("trunk",p+Vector3.UP*h*0.42,Vector3(h*0.060,h*0.85,h*0.060),Color("#d1c5a4"),yaw))
        for i: int in range(2):
            var f := float(i)
            var width := h*(0.41-f*0.14)
            parts.append(_part("stone",p+crown_offset(h,i),Vector3(width,h*0.47,width),tree[4+i],yaw+f))
    return parts

func _part(mesh: String, at: Vector3, size: Vector3, colour: Color, yaw: float) -> Array:
    return [mesh,Transform3D(Basis(Vector3.UP,yaw).scaled_local(size),at),colour]

## The instances go in as one buffer, 12 floats of the transform by rows and 4 of the colour: unlike
## the calls for one instance, it also stays readable in --headless, for tests/gfx_forest.gd.
func _add_batch(mesh: String, sector: Vector2i, instances: Array) -> void:
    var buffer := PackedFloat32Array()
    for instance: Array in instances:
        var t: Transform3D = instance[0]
        var c: Color = instance[1]
        buffer.append_array(PackedFloat32Array([
            t.basis.x.x,t.basis.y.x,t.basis.z.x,t.origin.x,
            t.basis.x.y,t.basis.y.y,t.basis.z.y,t.origin.y,
            t.basis.x.z,t.basis.y.z,t.basis.z.z,t.origin.z,
            c.r,c.g,c.b,c.a]))
    var mm := MultiMesh.new()
    mm.transform_format = MultiMesh.TRANSFORM_3D
    mm.use_colors = true
    mm.mesh = meshes[mesh]
    mm.instance_count = instances.size()
    mm.buffer = buffer
    var node := MultiMeshInstance3D.new()
    node.name = "%s_%d_%d" % [mesh,sector.x,sector.y]
    node.multimesh = mm
    node.material_override = material
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(node)
