extends SceneTree
## Writes tests/fixtures/gfx_scatter.json, the reference for tests/gfx_forest.gd. Not a test: run it by hand,
## on a copy of the commit whose scatter is the reference (the first one: 1f77cbb, 0.39.0), with this file
## and tests/gfx_forest_summary.gd copied there. It needs a terrain whose trees go through `_put`, so it
## refuses a tree that batches them in forest_visuals.gd.
## Since 0.48 the reference is 1f77cbb without the trees and stones where the big rock stands: written on that
## copy with summit_layout.gd and its data beside it, and `SummitLayout.keep_clear` in its two lists of sites
## to keep clear. The colliders are counted by hand: one body less, the old ridge, and two more, road and rock.
## An existing reference is replaced only with -- --overwrite.
const Summary = preload("res://tests/gfx_forest_summary.gd")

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

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    if FileAccess.file_exists(Summary.PATH) and "--overwrite" not in OS.get_cmdline_user_args():
        print("%s exists and is left as it is; -- --overwrite replaces it" % Summary.PATH)
        quit(1)
        return
    var course := Old.new()
    root.add_child(course)
    await physics_frame
    if course.parts.is_empty():
        print("no tree part went through _put: this is not the terrain of the reference, nothing is written")
        course.free()
        quit(1)
        return
    var data := {"scatter":Summary.scatter_summary(course.scatter_spots),"trees":Summary.tree_summary(course.trees),
        "parts":{},"colliders":Summary.collider_summary(course)}
    for kind: String in course.parts:
        data.parts[kind] = Summary.part_summary(course.parts[kind])
    course.free()
    DirAccess.make_dir_recursive_absolute(Summary.PATH.get_base_dir())
    FileAccess.open(Summary.PATH,FileAccess.WRITE).store_string(JSON.stringify(data," ",false,true)+"\n")
    print("WROTE %d spots, %d trees" % [data.scatter.count,data.trees.count])
    quit()
