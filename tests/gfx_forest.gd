extends SceneTree
## Nothing stands elsewhere than in 0.39.0, and a profile only changes how the trees are batched and
## how far the near ones reach. Every tree is drawn once: by the near level or by the far one.
## Also run with `-- --mobile-quality` and with `-- --gfx-disable=forest`, where the old cones are
## compared with 0.39.0 piece by piece. In --headless a MultiMesh keeps only its buffer: it is read here.
const Terrain = preload("res://expedition_terrain.gd")
const Summary = preload("res://tests/gfx_forest_summary.gd")
const GraphicsProfile = preload("res://graphics_profile.gd")
const OldTrees = preload("res://forest_old.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const REACH := 2.0 # metres: how far a crown of a birch stands aside of its trunk, with room
const NEAR_TRIANGLES := 320 # of one near tree, the budget of a weak phone
const STRIDE := 20 # floats of an instance: 3×4 transform by rows, white, tint and phase
const FAR_TRIANGLES := 90   # of one far tree: the whole forest is drawn with it
var failures := 0
var reference: Dictionary = {}
var old_look := GraphicsProfile.disabled("forest")
var profile_at_entry: Variant = null # of the course, at the moment it entered the tree

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func profile(id: StringName, web := false) -> Dictionary:
    return GraphicsProfile.resolve(id,false,web)

func sizes_per_profile() -> void:
    var sizes := func(p: Dictionary) -> Array: return [p.forest_sector_m,p.forest_cell_m,p.lod_near_m]
    check(sizes.call(profile(&"mobile")) == [96.0,48.0,45.0] and sizes.call(profile(&"balanced")) == [96.0,96.0,80.0]
        and sizes.call(profile(&"ultra")) == [96.0,96.0,80.0],"sizes of the profiles: far sectors, near cells, hand-over")
    check(sizes.call(profile(&"balanced",true)) == sizes.call(profile(&"mobile")),"a browser hands its trees over as a phone does")

## A course as lab.gd makes it: the profile is there before the first build.
func build(id: StringName = &"") -> Node3D:
    var course := Terrain.new()
    if id != &"":
        course.set("profile",profile(id))
    root.add_child(course)
    await physics_frame
    return course

## JSON has no integers: both sides go through it.
func same(a: Variant, b: Variant) -> bool:
    return JSON.parse_string(JSON.stringify(a,"",true,true)) == JSON.parse_string(JSON.stringify(b,"",true,true))

func scatter_is_stable() -> void:
    for id: StringName in [&"",&"",&"mobile",&"balanced",&"ultra"]:
        var course := await build(id)
        var got: Dictionary = Summary.scatter_summary(course.scatter_spots)
        var label := "scatter_is_stable (%s)" % ("no profile" if id == &"" else id)
        check(same(got,reference.scatter),"%s: %d spots, as in 0.39.0" % [label,got.count])
        if not same(got,reference.scatter):
            for point: Array in reference.scatter.sample:
                var i := int(point[0])
                if i >= course.scatter_spots.size() or course.scatter_spots[i].distance_to(Vector2(point[1],point[2])) > 0.002:
                    print("  first moved sample: spot %d, was (%s, %s)" % [i,point[1],point[2]])
                    break
        course.free()

func no_new_tree_colliders() -> void:
    var course := await build()
    var got: Dictionary = Summary.collider_summary(course)
    check(same(got,reference.colliders),"no_new_tree_colliders: %d bodies, %d shapes" % [got.bodies,got.shapes])
    course.free()

func sector_nodes(forest: Node) -> Array:
    return forest.find_children("*","MultiMeshInstance3D",false,false)

## The instances of the sectors, by mesh, as the fixture keeps them.
func parts_of(forest: Node) -> Dictionary:
    var parts := {}
    for node: MultiMeshInstance3D in sector_nodes(forest):
        var kind := String(node.name).get_slice("_",0)
        var buffer := node.multimesh.buffer
        if not parts.has(kind): parts[kind] = []
        for i in node.multimesh.instance_count:
            parts[kind].append(buffer.slice(i*Summary.STRIDE,(i+1)*Summary.STRIDE))
    var summary := {}
    for kind: String in parts:
        summary[kind] = Summary.part_summary(parts[kind])
    return summary

## Every instance stands in the sector that its node is named after.
func strays(forest: Node, size: float) -> int:
    var found := 0
    for node: MultiMeshInstance3D in sector_nodes(forest):
        var name := String(node.name).split("_")
        var cell := Rect2(Vector2(int(name[1]),int(name[2]))*size,Vector2(size,size)).grow(REACH)
        var buffer := node.multimesh.buffer
        for i in node.multimesh.instance_count:
            found += int(not cell.has_point(Vector2(buffer[i*Summary.STRIDE+3],buffer[i*Summary.STRIDE+11])))
    return found

func trees_stand_as_before(forest: Node) -> void:
    var trees: Array = forest.trees.map(func(t: Array) -> Array: return [String(t[0]),t[1].x,t[1].z,t[2]])
    check(same(Summary.tree_summary(trees),reference.trees),"the trees of 0.39.0: %d" % trees.size())

## --gfx-disable=forest: the cones of 0.39.0, and nothing of the new trees.
func old_trees_are_in_sectors() -> void:
    var course := await build(&"mobile")
    var forest: Node = course.get_node("Forest")
    trees_stand_as_before(forest)
    check(forest.models.is_empty() and forest.material == course.ground_material(),"the old look loads no new tree")
    var size := float(profile(&"mobile").forest_sector_m)
    check(same(parts_of(forest),reference.parts),"every trunk, cone and crown of 0.39.0 is in a sector, placed and coloured as before")
    check(strays(forest,size) == 0,"every instance stands in its own sector")
    var cells := {}
    var wrong := 0
    for node: MultiMeshInstance3D in sector_nodes(forest):
        cells[String(node.name).substr(String(node.name).find("_"))] = true
        wrong += int(node.material_override != course.ground_material() or node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
    check(forest.sector_count == cells.size() and forest.sector_count > 1,"sector_count: %d" % forest.sector_count)
    check(wrong == 0,"sectors wear the ground material and cast no shadow")

    # A change of profile rebuilds only when the size changes, and leaves nothing behind.
    var first: Array = sector_nodes(forest).map(func(n: Node) -> int: return n.get_instance_id())
    var counts := [sector_nodes(forest).size(),forest.sector_count]
    var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
    forest.apply_profile(profile(&"mobile"))
    check(first == sector_nodes(forest).map(func(n: Node) -> int: return n.get_instance_id()),"the same size keeps the same nodes")
    forest.apply_profile({"forest_sector_m":36.0})
    check(forest.sector_count > counts[1] and strays(forest,36.0) == 0 and same(parts_of(forest),reference.parts),
        "a finer size batches the same trees again: %d sectors" % forest.sector_count)
    for id: StringName in [&"balanced",&"ultra",&"mobile"]:
        forest.apply_profile(profile(id))
    check(counts == [sector_nodes(forest).size(),forest.sector_count] and strays(forest,size) == 0
        and nodes == Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
        "mobile, balanced, ultra, mobile: as many nodes and sectors as before, none waiting to be freed")
    course.free()

## [level, cell, transform, tint and phase] of every instance of the new trees.
func instances(forest: Node) -> Array:
    var found: Array = []
    for node: MultiMeshInstance3D in sector_nodes(forest):
        var name := String(node.name).split("_") # fir_near_-1_2
        var buffer := node.multimesh.buffer
        for i in node.multimesh.instance_count:
            var d := buffer.slice(i*STRIDE,(i+1)*STRIDE)
            found.append({"kind":name[0],"near":name[1]=="near","node":node,"cell":Vector2i(int(name[2]),int(name[3])),
                "foot":Vector3(d[3],d[7],d[11]),"up":Vector3(d[1],d[5],d[9]),"data":d})
    return found

## What a camera draws, by the rules of the engine and of the shader: a near cell is there up to its
## range, measured to the middle of its box, and in each level a tree shows on its side of the hand-over.
func drawn_wrongly(forest: Node, camera: Vector3, hand_over: float) -> int:
    var times := {}
    for one: Dictionary in instances(forest):
        var key: Vector3 = one.foot
        if not times.has(key): times[key] = 0
        var node: MultiMeshInstance3D = one.node
        var there := node.visibility_range_end <= 0.0 or camera.distance_to(node.multimesh.custom_aabb.get_center()) <= node.visibility_range_end
        times[key] += int(there and (camera.distance_to(key) < hand_over) == one.near)
    return times.values().count(0)+times.values().filter(func(n: int) -> bool: return n > 1).size()

func every_tree_has_both_levels(course: Node3D) -> void:
    var forest: Node = course.get_node("Forest")
    trees_stand_as_before(forest)
    var want := profile(&"mobile")
    var all := instances(forest)
    var near := {}
    var far := {}
    var strange := 0
    for one: Dictionary in all:
        var level: Dictionary = near if one.near else far
        var size := float(want.forest_cell_m if one.near else want.forest_sector_m)
        strange += int(level.has(one.foot) or one.cell != Vector2i(floori(one.foot.x/size),floori(one.foot.z/size)))
        level[one.foot] = one.data
    check(strange == 0 and near.size() == forest.trees.size() and far.size() == forest.trees.size(),
        "every tree is once in a far sector of %.0f m and once in a near cell of %.0f m" % [want.forest_sector_m,want.forest_cell_m])
    check(near.keys().all(func(foot: Vector3) -> bool: return far.get(foot) == near[foot]),"both levels place and tint a tree the same")
    var feet := {}
    for tree: Array in forest.trees:
        feet[Vector3(tree[1])] = tree
    var off := 0
    var leans: Array[float] = []
    for one: Dictionary in all:
        var tree: Array = feet.get(one.foot,[])
        off += int(tree.is_empty() or tree[0] != StringName(one.kind) or absf(one.up.length()-tree[2]) > 0.001)
        leans.append(rad_to_deg(one.up.angle_to(Vector3.UP)))
    check(off == 0,"every tree stands on its foot and keeps its height")
    check(leans.max() > 0.5 and leans.max() < 4.0,"trees lean a little: up to %.1f degrees" % leans.max())
    var phases := {}
    for data: PackedFloat32Array in near.values():
        phases[snappedf(data[19],0.01)] = true
    check(phases.size() > 60 and phases.keys().min() >= 0.0 and phases.keys().max() <= 1.0,"the trees sway each in its own time (%d phases)" % phases.size())
    var again := await build(&"mobile")
    check(sector_nodes(forest).map(func(n: MultiMeshInstance3D) -> PackedFloat32Array: return n.multimesh.buffer)
        == sector_nodes(again.get_node("Forest")).map(func(n: MultiMeshInstance3D) -> PackedFloat32Array: return n.multimesh.buffer),
        "a second build makes the same trees")
    again.free()
    var wrong := 0
    for node: MultiMeshInstance3D in sector_nodes(forest):
        wrong += int(node.material_override != forest.material or node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
    check(wrong == 0 and forest.material is ShaderMaterial and forest.material.shader.resource_path == "res://foliage.gdshader",
        "one material for all the trees, no shadows")
    check(not course._prop.has("pine"),"the old cone is not built beside the new trees")

func lod_boundaries(forest: Node) -> void:
    for id: StringName in [&"balanced",&"ultra",&"mobile"]:
        var want := profile(id)
        forest.apply_profile(want)
        check(is_equal_approx(float(forest.material.get_shader_parameter("hand_over")),want.lod_near_m),
            "lod_boundaries (%s): both levels hand over at %.0f m" % [id,want.lod_near_m])
        var short := 0
        var spare := 0.0
        var limited_far := 0
        for one: Dictionary in instances(forest):
            var node: MultiMeshInstance3D = one.node
            if not one.near:
                limited_far += int(node.visibility_range_end > 0.0)
                continue
            var box := node.multimesh.custom_aabb
            short += int(node.visibility_range_end < want.lod_near_m+one.foot.distance_to(box.get_center()) or not box.has_point(one.foot+one.up))
        for node: MultiMeshInstance3D in sector_nodes(forest):
            if node.visibility_range_end > 0.0:
                spare = maxf(spare,node.visibility_range_end-want.lod_near_m-node.multimesh.custom_aabb.size.length()*0.5)
        check(short == 0 and limited_far == 0,"lod_boundaries (%s): a cell is drawn until its last tree is handed over, a far sector always" % id)
        check(spare < 3.0,"lod_boundaries (%s): and not longer than that (%.1f m)" % [id,spare])
        var missing := 0
        for step in 41: # 10 m of road each way through the boundaries of many trees, 0.25 m a step
            missing += drawn_wrongly(forest,Vector3(4.0,2.4,60.0+step*0.25),want.lod_near_m)
            missing += drawn_wrongly(forest,Vector3(4.0,2.4+step*1.5,70.0-step*0.25),want.lod_near_m)
        check(missing == 0,"lod_boundaries (%s): on the road and in a climb every tree is drawn once" % id)
    # The two levels must not decide by two expressions: one test in the shader, by the marks of the mesh.
    var code: String = FileAccess.get_file_as_string("res://foliage.gdshaderinc")
    check(code.count("hand_over") > 0 and code.count("< hand_over") == 1,"lod_boundaries: the shader compares the distance in one place")

func profiles_change_the_batches(forest: Node) -> void:
    var ids := func() -> Array: return sector_nodes(forest).map(func(n: Node) -> int: return n.get_instance_id())
    var first: Array = ids.call()
    var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
    var sectors: int = forest.sector_count
    var material: Material = forest.material
    check(sectors > 1 and nodes > first.size(),"sector_count: %d" % sectors)
    forest.apply_profile(profile(&"mobile"))
    check(first == ids.call(),"the same profile keeps the same nodes")
    var finer := profile(&"mobile")
    finer.forest_cell_m = 24.0
    forest.apply_profile(finer)
    check(first.size() < ids.call().size() and forest.sector_count == sectors,"finer near cells: the same far sectors")
    for id: StringName in [&"balanced",&"ultra",&"mobile"]:
        forest.apply_profile(profile(id))
    check(ids.call().size() == first.size() and forest.sector_count == sectors and forest.material == material
        and nodes == Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
        "mobile, balanced, ultra, mobile: as many nodes and sectors as before, none waiting to be freed")
    check(instances(forest).size() == forest.trees.size()*2,"and every tree still twice in the batches")

## The box of the vertices that carry the tint of the tree (the leaves), or of the others.
func mesh_box(mesh: Mesh, leaves: bool) -> AABB:
    var arrays := mesh.surface_get_arrays(0)
    var box: Variant = null
    for i in arrays[Mesh.ARRAY_VERTEX].size():
        if (arrays[Mesh.ARRAY_COLOR][i].a > 0.0) != leaves: continue
        box = AABB(arrays[Mesh.ARRAY_VERTEX][i],Vector3.ZERO) if box == null else box.expand(arrays[Mesh.ARRAY_VERTEX][i])
    return AABB() if box == null else box

func the_meshes_are_light(models: Dictionary, props: Dictionary) -> void:
    var names := models.keys()
    names.sort()
    check(names == ["birch_far","birch_near","fir_far","fir_near"],"four meshes: %s" % [names])
    # The box of the leaves of the old trees, 1 high: three cones, two balls.
    var old := {}
    for kind: String in ["fir","birch"]:
        var parts: Array = OldTrees.parts([StringName(kind),Vector3.ZERO,1.0,0.0,Color.WHITE,Color.WHITE])
        for part: Array in parts.slice(1):
            var piece: AABB = part[1]*(OldTrees.cone() if part[0] == "pine" else props[part[0]]).get_aabb()
            old[kind] = old[kind].merge(piece) if old.has(kind) else piece
    var formats := {}
    for name: String in models:
        var mesh: ArrayMesh = models[name]
        var arrays := mesh.surface_get_arrays(0)
        var triangles: int = arrays[Mesh.ARRAY_INDEX].size()/3
        var near := name.ends_with("near")
        formats[mesh.surface_get_format(0)] = true
        check(mesh.get_surface_count() == 1 and mesh.shadow_mesh == null and RenderingServer.mesh_get_surface(mesh.get_rid(),0).get("lods",[]).is_empty() and triangles <= (NEAR_TRIANGLES if near else FAR_TRIANGLES),
            "%s: one surface, no extras, %d triangles, %d vertices" % [name,triangles,arrays[Mesh.ARRAY_VERTEX].size()])
        var was: AABB = old[name.get_slice("_",0)]
        var crown := mesh_box(mesh,true)
        var trunk := mesh_box(mesh,false)
        var wide := (crown.size.x+crown.size.z)/(was.size.x+was.size.z)
        check(absf(crown.end.y/was.end.y-1.0) < 0.04 and absf(wide-1.0) < 0.08,
            "%s: as high and wide as the old one (%.3f and %.3f of it)" % [name,crown.end.y/was.end.y,wide])
        check(absf(trunk.position.y+0.05) < 0.003,"%s: the trunk goes 5 %% into the ground" % name)
        var strange := 0
        var moving := 0
        var catching := 0
        for i in arrays[Mesh.ARRAY_VERTEX].size():
            var at: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
            var marks: Vector2 = arrays[Mesh.ARRAY_TEX_UV2][i]
            strange += int(marks.x > -0.99 if not near else marks.x < -0.01 or marks.x > 1.001)
            strange += int(marks.y < -0.001 or marks.y > 1.001)
            strange += int(near and at.y < 0.05 and marks.x > 0.01)
            moving += int(marks.x > 0.7)
            catching += int(marks.y > 0.5)
        check(strange == 0 and (moving > 0) == near and catching > 0,"%s: marks of level, wind (0 at the root) and snow are in UV2" % name)
    check(formats.size() == 1,"one vertex format for all: one shader variant")
    # At the hand-over UV has brought the leaves of the near tree to the outline of the far one.
    for kind: String in old:
        var arrays: Array = (models[kind+"_near"] as ArrayMesh).surface_get_arrays(0)
        var box: Variant = null
        for i in arrays[Mesh.ARRAY_VERTEX].size():
            if arrays[Mesh.ARRAY_COLOR][i].a == 0.0: continue
            var at: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
            var way: Vector2 = arrays[Mesh.ARRAY_TEX_UV][i]
            at = Vector3(at.x*way.x,at.y+way.y,at.z*way.x)
            box = AABB(at,Vector3.ZERO) if box == null else box.expand(at)
        var far := mesh_box(models[kind+"_far"],true)
        check(box.position.distance_to(far.position) < 0.03 and box.end.distance_to(far.end) < 0.03,
            "%s: drawn in, the near tree fills the outline of the far one (%.3v, %.3v against %.3v, %.3v)" % [kind,box.position,box.end,far.position,far.end])

func note_profile(node: Node) -> void:
    if node.get_script() == Terrain:
        profile_at_entry = node.get("profile").duplicate()

## In the game the sizes come with the first build, and the limits of a phone leave the forest alone:
## a sector may be smaller than MobileQuality.HUGE, and in flight it must show at 300 m and at 560 m.
func in_the_game() -> void:
    node_added.connect(note_profile)
    var game: Node3D = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    for i in 30:
        await physics_frame
    var want := profile(&"mobile" if MobileQuality.wanted() else &"balanced")
    check(profile_at_entry == want,"lab.gd hands the course its profile before the course enters the tree")
    var forest: Node = game.course.get_node("Forest")
    check(forest.sector_count > 1 and is_equal_approx(forest.sector_m,want.forest_sector_m),"the game builds %.0f m sectors" % forest.sector_m)
    var ranges := func() -> Array: return sector_nodes(forest).map(func(n: GeometryInstance3D) -> Vector2: return Vector2(n.visibility_range_end,n.visibility_range_end_margin))
    var before: Array = ranges.call()
    MobileQuality.apply(game)
    var limited := sector_nodes(forest).filter(func(n: GeometryInstance3D) -> bool: return n.visibility_range_end > 0.0 and not "_near_" in n.name)
    check(limited.is_empty(),"phone limits: no far sector vanishes with distance (%d limited)" % limited.size())
    check(before == ranges.call(),"phone limits: the ranges of the near cells are left alone")
    if old_look:
        game.queue_free()
        return
    check(game.warmup.has(forest.material),"the material of the trees is warmed up")
    # A sample is drawn metres from the camera: a far tree would draw nothing there and compile nothing.
    var samples: Array = game.warmup._samples.filter(func(s: Dictionary) -> bool: return s.material == forest.material)
    check(samples.size() == 1 and samples[0].mesh in [forest.models.fir_near,forest.models.birch_near] and samples[0].instanced and samples[0].custom and not samples[0].shadow,
        "by one sample: a near tree, as an instance with its own data")
    game.winter.toggle()
    game.winter.advance(8.0,false)
    var half: float = forest.material.get_shader_parameter("snow_cover")
    game.winter.toggle()
    game.winter.advance(1.0,false)
    game.winter.advance(1.0,false)
    check(half > 0.3 and half < 0.5 and forest.material.get_shader_parameter("snow_cover") == 0.0,"snow lies on the trees with the cover of the winter (%.2f) and melts with it" % half)
    game.queue_free()

func _run() -> void:
    if not FileAccess.file_exists(Summary.PATH):
        check(false,"%s is missing: see tests/gfx_forest_fixture.gd" % Summary.PATH)
    else:
        reference = JSON.parse_string(FileAccess.get_file_as_string(Summary.PATH))
        sizes_per_profile()
        await scatter_is_stable()
        await no_new_tree_colliders()
        if old_look:
            await old_trees_are_in_sectors()
        else:
            var course := await build(&"mobile")
            var forest: Node = course.get_node("Forest")
            if forest.get("models") == null or forest.models.is_empty():
                check(false,"the forest has its new trees")
            else:
                the_meshes_are_light(forest.models,course._prop)
                await every_tree_has_both_levels(course)
                profiles_change_the_batches(forest)
                lod_boundaries(forest)
            course.free()
        await in_the_game()
    print("FAILURES %d" % failures)
    quit(int(failures > 0))
