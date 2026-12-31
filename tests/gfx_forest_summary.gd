extends RefCounted
## How a course is summed up, for tests/gfx_forest.gd and the writer of its reference,
## tests/gfx_forest_fixture.gd. Nothing here depends on how the terrain builds its trees.
const PATH := "res://tests/fixtures/gfx_scatter.json"
const SECTOR := 72.0 # metres: of the counts, not of the game's batches
const SAMPLES := 40
const STRIDE := 16   # floats of one MultiMesh instance with a colour: 3×4 transform by rows, then RGBA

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
