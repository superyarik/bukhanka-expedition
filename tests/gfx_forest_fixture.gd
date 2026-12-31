extends SceneTree
## Writes tests/fixtures/gfx_scatter.json, the reference for tests/gfx_forest.gd. Not a test: run it by hand,
## on a copy of the commit whose scatter is the reference (the first one: 1f77cbb, 0.39.0). It needs the
## old `_fir`, `_birch` and `_put`, so it cannot be run on a tree that batches trees in forest_visuals.gd.
## The test only reads the file; it takes from here the way to sum up a course.
## An existing reference is replaced only with -- --overwrite.
const Terrain = preload("res://expedition_terrain.gd")
const PATH := "res://tests/fixtures/gfx_scatter.json"
const SECTOR := 72.0 # metres: of the counts, not of the game's batches
const SAMPLES := 40
const STRIDE := 16   # floats of one MultiMesh instance with a colour: 3×4 transform by rows, then RGBA

## The old terrain, telling which of its parts belong to trees.
class Old extends "res://expedition_terrain.gd":
    var trees: Array = []                   # [kind, x, z, height]
    var parts: Dictionary = {}              # mesh -> Array of instances, STRIDE floats each
    var _in_tree := false

    func _fir(p: Vector3,h: float, skip_placement := false) -> void:
        _note("fir",p,h,skip_placement)
        super(p,h,skip_placement)
        _in_tree = false

    func _birch(p: Vector3,h: float, skip_placement := false) -> void:
        _note("birch",p,h,skip_placement)
        super(p,h,skip_placement)
        _in_tree = false

    func _note(kind: String,p: Vector3,h: float,skipped: bool) -> void:
        _in_tree = not skipped
        if _in_tree: trees.append([kind,p.x,p.z,h])

    func _put(kind: String,p: Vector3,s: Vector3,c: Color,yaw: float=0.0,roll: float=0.0) -> void:
        super(kind,p,s,c,yaw,roll)
        if not _in_tree: return
        var last: Array = _entries["%s_%d" % [kind,floori((p.z+28.0)/36.0)]][1].back()
        var t: Transform3D = last[0]
        var colour: Color = last[1]
        if not parts.has(kind): parts[kind] = []
        parts[kind].append(PackedFloat32Array([
            t.basis.x.x,t.basis.y.x,t.basis.z.x,t.origin.x,
            t.basis.x.y,t.basis.y.y,t.basis.z.y,t.origin.y,
            t.basis.x.z,t.basis.y.z,t.basis.z.z,t.origin.z,
            colour.r,colour.g,colour.b,colour.a]))

static func mm(value: float) -> int:
    return roundi(value*1000.0)

## Lengths rounded to 1 mm and written as whole millimetres, "x,z;", in the order of the scatter.
static func scatter_summary(spots: PackedVector2Array) -> Dictionary:
    var lines := PackedStringArray()
    for at in spots:
        lines.append("%d,%d" % [mm(at.x),mm(at.y)])
    var sample: Array = []
    for k in SAMPLES:
        var i := k*(spots.size()-1)/(SAMPLES-1)
        sample.append([i,snappedf(spots[i].x,0.001),snappedf(spots[i].y,0.001)])
    return {"count":spots.size(),"fingerprint":";".join(lines).sha256_text(),"sample":sample,"sectors":_sectors(spots)}

## Trees as [kind, x, z, height], in any order.
static func tree_summary(trees: Array) -> Dictionary:
    var lines := PackedStringArray()
    var spots := PackedVector2Array()
    for tree: Array in trees:
        lines.append("%s,%d,%d,%d" % [tree[0],mm(tree[1]),mm(tree[2]),mm(tree[3])])
        spots.append(Vector2(tree[1],tree[2]))
    lines.sort()
    return {"count":trees.size(),"fingerprint":";".join(lines).sha256_text(),"sectors":_sectors(spots)}

## Instances of one mesh in any order: the transform rounded to 0.001, the colour bit for bit.
static func part_summary(instances: Array) -> Dictionary:
    var lines := PackedStringArray()
    for data: PackedFloat32Array in instances:
        var values := PackedStringArray()
        for i in 12:
            values.append(str(mm(data[i])))
        lines.append(",".join(values)+","+data.slice(12,STRIDE).to_byte_array().hex_encode())
    lines.sort()
    return {"count":instances.size(),"fingerprint":";".join(lines).sha256_text()}

static func collider_summary(course: Node) -> Dictionary:
    return {"bodies":course.find_children("*","CollisionObject3D",true,false).size(),
        "shapes":course.find_children("*","CollisionShape3D",true,false).size()}

static func _sectors(spots: PackedVector2Array) -> Dictionary:
    var counts := {}
    for at in spots:
        var key := "%d,%d" % [floori(at.x/SECTOR),floori(at.y/SECTOR)]
        counts[key] = int(counts.get(key,0))+1
    return counts

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    if FileAccess.file_exists(PATH) and "--overwrite" not in OS.get_cmdline_user_args():
        print("%s exists and is left as it is; -- --overwrite replaces it" % PATH)
        quit(1)
        return
    var course := Old.new()
    root.add_child(course)
    await physics_frame
    var data := {"scatter":scatter_summary(course.scatter_spots),"trees":tree_summary(course.trees),
        "parts":{},"colliders":collider_summary(course)}
    for kind: String in course.parts:
        data.parts[kind] = part_summary(course.parts[kind])
    course.free()
    DirAccess.make_dir_recursive_absolute(PATH.get_base_dir())
    FileAccess.open(PATH,FileAccess.WRITE).store_string(JSON.stringify(data," ",false,true)+"\n")
    print("WROTE %d spots, %d trees" % [data.scatter.count,data.trees.count])
    quit()
