extends SceneTree
## Nothing stands elsewhere than in 0.39.0, and a profile only changes how the trees are batched and
## which levels they have. Every tree is drawn once, by one of its levels: two on a phone, four on a PC.
## Also run with `-- --mobile-quality`, `-- --gfx-profile=balanced`, `-- --gfx-profile=ultra` and with
## `-- --gfx-disable=forest`, where the old cones are compared with 0.39.0 piece by piece.
## In --headless a MultiMesh keeps only its buffer: it is read here.
const Terrain = preload("res://expedition_terrain.gd")
const Summary = preload("res://tests/gfx_forest_summary.gd")
const GraphicsProfile = preload("res://graphics_profile.gd")
const Meshes = preload("res://tests/gfx_forest_meshes.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const ShaderWarmup = preload("res://shader_warmup.gd")
const REACH := 2.0 # metres: how far a crown of a birch stands aside of its trunk, with room
const STRIDE := 20 # floats of an instance: 3×4 transform by rows, white, tint and phase
const CARDS := ["res://art/forest/trees_pc.glb","res://art/forest/foliage_1024.png","res://foliage_cards.gdshader"]
const KEPT := ["res://art/forest/foliage_1024.png","res://foliage_cards.gdshader"] # of them, once the meshes are taken out of their scene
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

## The profile that the game takes with the flags of this run.
func running_profile() -> Dictionary:
    var asked := &"balanced"
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--gfx-profile="):
            asked = StringName(arg.trim_prefix("--gfx-profile="))
    return profile(&"mobile" if MobileQuality.wanted() else asked)

func sizes_per_profile() -> void:
    var phone := profile(&"mobile")
    check(phone.get("forest_detail") == false and [phone.forest_sector_m,phone.forest_cell_m,phone.lod_near_m] == [96.0,48.0,45.0],
        "a phone: no trees of cards, far sectors of 96 m, near cells of 48 m, one hand-over at 45 m")
    for id: StringName in [&"balanced",&"ultra"]:
        var pc := profile(id)
        check(pc.get("forest_detail") == true and [pc.get("lod_near_m"),pc.get("lod_mid_m"),pc.get("lod_far_m")] == [30.0,80.0,150.0]
            and [pc.forest_sector_m,pc.forest_cell_m] == [96.0,24.0],
            "%s: trees of cards, handed over at 30, 80 and 150 m, cells of 24 m next to the camera" % id)
    var keys := func(p: Dictionary) -> Array: return p.keys().filter(func(k: String) -> bool: return k.begins_with("forest_") or k.begins_with("lod_")).map(func(k: String) -> Array: return [k,p[k]])
    for id: StringName in [&"balanced",&"ultra"]:
        check(keys.call(profile(id,true)) == keys.call(phone),"%s in a browser has the trees of a phone" % id)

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
        check(same(got,reference.scatter),"%s: %d spots, as in 0.39.0 without the site of the rock" % [label,got.count])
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
    var levels := {}
    for level: Dictionary in forest.levels:
        levels[level.name] = level
    for node: MultiMeshInstance3D in sector_nodes(forest):
        var name := String(node.name).split("_") # fir_near_-1_2
        var buffer := node.multimesh.buffer
        for i in node.multimesh.instance_count:
            var d := buffer.slice(i*STRIDE,(i+1)*STRIDE)
            found.append({"kind":name[0],"level":levels[name[1]],"node":node,"cell":Vector2i(int(name[2]),int(name[3])),
                "foot":Vector3(d[3],d[7],d[11]),"up":Vector3(d[1],d[5],d[9]),"data":d})
    return found

## What a camera draws, by the rules of the engine and of the shader: a batch is there in its range,
## measured to the middle of its box, and in it a tree shows between the two distances of its level.
func drawn_wrongly(all: Array, camera: Vector3) -> int:
    var times := {}
    for one: Dictionary in all:
        var key: Vector3 = one.foot
        if not times.has(key): times[key] = 0
        var node: MultiMeshInstance3D = one.node
        var middle := camera.distance_to(node.multimesh.custom_aabb.get_center())
        var there := middle >= node.visibility_range_begin and (node.visibility_range_end <= 0.0 or middle < node.visibility_range_end)
        var away := camera.distance_to(key)
        times[key] += int(there and one.level.from <= away and away < one.level.to)
    return times.values().count(0)+times.values().filter(func(n: int) -> bool: return n > 1).size()

func every_tree_has_its_levels(course: Node3D, id: StringName) -> void:
    var forest: Node = course.get_node("Forest")
    trees_stand_as_before(forest)
    var want := profile(id)
    var all := instances(forest)
    var by_level := {}
    var strange := 0
    for one: Dictionary in all:
        var name: String = one.level.name
        if not by_level.has(name): by_level[name] = {}
        var size: float = one.level.cell
        strange += int(by_level[name].has(one.foot) or one.cell != Vector2i(floori(one.foot.x/size),floori(one.foot.z/size)))
        strange += int(one.node.multimesh.mesh != forest.models["%s_%s" % [one.kind,name]] or one.node.material_override != one.level.material)
        by_level[name][one.foot] = one.data
    check(strange == 0 and by_level.size() == (4 if want.forest_detail else 2)
        and by_level.values().all(func(level: Dictionary) -> bool: return level.size() == forest.trees.size()),
        "%s: every tree is once in a batch of every level: %s" % [id,by_level.keys()])
    var far: Dictionary = by_level.far
    check(by_level.values().all(func(level: Dictionary) -> bool: return level.keys().all(func(foot: Vector3) -> bool: return far.get(foot) == level[foot])),
        "%s: every level places and tints a tree the same" % id)
    var feet := {}
    for tree: Array in forest.trees:
        feet[Vector3(tree[1])] = tree
    var off := 0
    var leans: Array[float] = []
    for one: Dictionary in all:
        var tree: Array = feet.get(one.foot,[])
        off += int(tree.is_empty() or tree[0] != StringName(one.kind) or absf(one.up.length()-tree[2]) > 0.001)
        leans.append(rad_to_deg(one.up.angle_to(Vector3.UP)))
    check(off == 0,"%s: every tree stands on its foot and keeps its height" % id)
    check(leans.max() > 0.5 and leans.max() < 4.0,"%s: trees lean a little: up to %.1f degrees" % [id,leans.max()])
    var phases := {}
    for data: PackedFloat32Array in far.values():
        phases[snappedf(data[19],0.01)] = true
    check(phases.size() > 60 and phases.keys().min() >= 0.0 and phases.keys().max() <= 1.0,"%s: the trees sway each in its own time (%d phases)" % [id,phases.size()])
    var again := await build(id)
    check(sector_nodes(forest).map(func(n: MultiMeshInstance3D) -> PackedFloat32Array: return n.multimesh.buffer)
        == sector_nodes(again.get_node("Forest")).map(func(n: MultiMeshInstance3D) -> PackedFloat32Array: return n.multimesh.buffer),
        "%s: a second build makes the same trees" % id)
    again.free()
    var shaders := {}
    var wrong := 0
    for level: Dictionary in forest.levels:
        shaders[level.material.shader.resource_path.get_file()] = true
    for node: MultiMeshInstance3D in sector_nodes(forest):
        wrong += int(node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
    check(wrong == 0 and shaders.keys() == (["foliage_cards.gdshader","foliage.gdshader"] if want.forest_detail else ["foliage.gdshader"]),
        "%s: no shadows, drawn with %s" % [id,shaders.keys()])
    check(not course._prop.has("pine"),"%s: the old cone is not built beside the new trees" % id)

## The box that the engine culls a batch by holds every crown, not only the foot and the top.
func crowns_are_in_their_boxes(forest: Node, id: StringName) -> void:
    var crowns := {}
    for name: String in forest.models:
        crowns[name] = Meshes.ring_of(forest.models[name])
    var out := 0
    for one: Dictionary in instances(forest):
        var d: PackedFloat32Array = one.data
        var stand := Transform3D(Basis(Vector3(d[0],d[4],d[8]),Vector3(d[1],d[5],d[9]),Vector3(d[2],d[6],d[10])),one.foot)
        var node: MultiMeshInstance3D = one.node
        var box := node.multimesh.custom_aabb.grow(0.001)
        for point: Vector3 in stand*(crowns["%s_%s" % [one.kind,one.level.name]] as PackedVector3Array):
            if not box.has_point(point):
                out += 1
                break
    check(out == 0,"%s: the box of every batch holds the crowns of its trees (%d stick out)" % [id,out])

func lod_boundaries(forest: Node) -> void:
    for id: StringName in [&"balanced",&"ultra",&"mobile"]:
        forest.apply_profile(profile(id))
        var levels: Array = forest.levels
        var gaps := int(levels[0].from != 0.0)+int(levels[-1].to < 10000.0)
        for i in levels.size()-1:
            gaps += int(levels[i].to != levels[i+1].from)
        for level: Dictionary in levels:
            gaps += int(level.material.get_shader_parameter("level_from") != level.from or level.material.get_shader_parameter("level_to") != level.to)
        check(gaps == 0,"lod_boundaries (%s): the levels follow each other without a gap, and their materials know it: %s" % [id,levels.map(func(l: Dictionary) -> Array: return [l.name,l.from,l.to])])
        var all := instances(forest)
        var short := 0
        for one: Dictionary in all:
            var node: MultiMeshInstance3D = one.node
            var reach: float = one.foot.distance_to(node.multimesh.custom_aabb.get_center())
            short += int(one.level.to < 10000.0 and node.visibility_range_end < one.level.to+reach)
            short += int(one.level.to >= 10000.0 and node.visibility_range_end > 0.0)
            short += int(node.visibility_range_begin > maxf(one.level.from-reach,0.0))
        check(short == 0,"lod_boundaries (%s): a batch is drawn as long as one of its trees is, the far trees to any distance" % id)
        var spare := 0.0
        for node: MultiMeshInstance3D in sector_nodes(forest):
            if node.visibility_range_end > 0.0:
                var level: Dictionary = levels.filter(func(l: Dictionary) -> bool: return "_%s_" % l.name in node.name)[0]
                spare = maxf(spare,node.visibility_range_end-level.to-node.multimesh.custom_aabb.size.length()*0.5)
        check(spare < 3.0,"lod_boundaries (%s): and not much longer than that (%.1f m)" % [id,spare])
        var wrong := 0
        for step in 21: # 10 m of road each way through the boundaries of many trees, 0.5 m a step
            wrong += drawn_wrongly(all,Vector3(4.0,2.4,60.0+step*0.5))
            wrong += drawn_wrongly(all,Vector3(4.0,2.4+step*9.0,70.0-step*0.5))
        check(wrong == 0,"lod_boundaries (%s): on the road and in a climb to 180 m every tree is drawn once" % id)

## The shaders decide for themselves which level draws a tree: their rule is taken out of the code and
## asked the same questions as the levels here. Both must ask it, and hide the tree when it says no.
func the_rule_of_the_shader(forest: Node) -> void:
    var include := RegEx.create_from_string("//[^\n]*").sub(FileAccess.get_file_as_string("res://foliage.gdshaderinc"),"",true)
    var found := RegEx.create_from_string("bool drawn_here\\(highp float away\\) \\{\\s*return ([^;]+);\\s*\\}").search(include)
    var rule := Expression.new()
    check(found != null and rule.parse(found.get_string(1).replace("&&","and").replace("||","or").replace("!(","not ("),["away","level_from","level_to"]) == OK,
        "the rule of the shader: %s" % (found.get_string(1) if found != null else "not found"))
    if found == null:
        return
    for id: StringName in [&"balanced",&"mobile"]:
        forest.apply_profile(profile(id))
        var wrong := 0
        for away: float in [0.0,0.5,14.9,29.999,30.0,30.001,44.999,45.0,45.001,79.999,80.0,80.001,149.999,150.0,150.001,560.0,3000.0]:
            var drawing: Array = forest.levels.filter(func(level: Dictionary) -> bool: return rule.execute([away,
                level.material.get_shader_parameter("level_from"),level.material.get_shader_parameter("level_to")]) == true)
            wrong += int(drawing.size() != 1 or not (drawing[0].from <= away and away < drawing[0].to))
        check(wrong == 0,"the rule of the shader (%s): one level at every distance, the one of forest_visuals.gd" % id)
    check(include.count("level_from") == 2 and RegEx.create_from_string("\\blevel_to\\b").search_all(include).size() == 4,"the rule of the shader: nothing else decides by the two distances")
    for file: String in ["foliage","foliage_cards"]:
        var code := RegEx.create_from_string("//[^\n]*").sub(FileAccess.get_file_as_string("res://%s.gdshader" % file),"",true)
        var asked := RegEx.create_from_string("void vertex\\(\\) \\{\\s*highp float away = distance\\(CAMERA_POSITION_WORLD, MODEL_MATRIX\\[3\\]\\.xyz\\);[^{}]*if \\(!drawn_here\\(away\\)\\) \\{\\s*VERTEX = vec3\\(0\\.0\\);\\s*MODELVIEW_MATRIX\\[3\\] = vec4\\(0\\.0, 0\\.0, 1\\.0, 1\\.0\\);\\s*\\}").search(code)
        check(asked != null and code.count("drawn_here") == 1 and code.count("MODELVIEW_MATRIX") == 1,"the rule of the shader: %s.gdshader hides a tree of another level, and only then" % file)

func profiles_change_the_batches(forest: Node) -> void:
    var ids := func() -> Array: return sector_nodes(forest).map(func(n: Node) -> int: return n.get_instance_id())
    var first: Array = ids.call()
    var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
    var sectors: int = forest.sector_count
    check(sectors > 1 and nodes > first.size(),"sector_count: %d" % sectors)
    forest.apply_profile(profile(&"mobile"))
    check(first == ids.call(),"the same profile keeps the same nodes")
    var finer := profile(&"mobile")
    finer.forest_cell_m = 24.0
    forest.apply_profile(finer)
    check(first.size() < ids.call().size() and forest.sector_count == sectors,"finer near cells: the same far sectors")
    check(cards_in_memory().is_empty() and forest.models.size() == 4,"a phone never loads the trees of a PC %s" % [cards_in_memory()])

    forest.set_snow(0.4)
    forest.apply_profile(profile(&"balanced"))
    var of_pc: Array = ids.call()
    check(cards_in_memory() == KEPT and forest.models.size() == 8,"a PC loads them")
    check(forest.levels.all(func(level: Dictionary) -> bool: return is_equal_approx(level.material.get_shader_parameter("snow_cover"),0.4)),
        "materials made later have the snow that lies")
    forest.set_snow(0.0)
    forest.apply_profile(profile(&"ultra"))
    check(of_pc == ids.call(),"balanced and ultra have the same trees: the same nodes")
    var pc_only := [weakref(forest.levels[0].material),weakref(forest.levels[1].material),weakref(forest.models.fir_full),weakref(forest.models.birch_sparse)]
    forest.apply_profile(profile(&"mobile"))
    check(ids.call().size() == first.size() and forest.sector_count == sectors and nodes == Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
        "phone, PC, phone: as many nodes and sectors as before, none waiting to be freed")
    check(pc_only.all(func(gone: WeakRef) -> bool: return gone.get_ref() == null) and cards_in_memory().is_empty(),
        "phone, PC, phone: no mesh, material or picture of the PC stays %s" % [cards_in_memory()])
    check(instances(forest).size() == forest.trees.size()*2,"and every tree still twice in the batches")

func cards_in_memory() -> Array:
    return CARDS.filter(func(file: String) -> bool: return ResourceLoader.has_cached(file))

## Android and the web packages leave the files out that only a PC loads.
func packages_without_pc_trees() -> void:
    var presets := ConfigFile.new()
    presets.load("res://export_presets.cfg")
    var left_out := {}
    for section: String in presets.get_sections():
        if not presets.has_section_key(section,"exclude_filter"): continue
        var filters := Array(str(presets.get_value(section,"exclude_filter")).split(",",false))
        left_out[presets.get_value(section,"name")] = Array(DirAccess.get_files_at("res://art/forest")).filter(func(file: String) -> bool:
            return not file.ends_with(".import") and filters.any(func(filter: String) -> bool: return ("art/forest/"+file).matchn(filter.strip_edges())))
    for name: String in ["Android","Web","Web Offline"]:
        check(left_out[name] == ["foliage_1024.png","trees_pc.glb"],"the %s package leaves out the trees of a PC and their atlas %s" % [name,left_out[name]])
    for name: String in ["Windows Desktop","macOS"]:
        check(left_out[name].is_empty(),"the %s package has them" % name)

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
    var want := running_profile()
    check(profile_at_entry == want,"lab.gd hands the course its profile before the course enters the tree")
    var forest: Node = game.course.get_node("Forest")
    check(forest.sector_count > 1 and is_equal_approx(forest.sector_m,want.forest_sector_m),"the game builds %.0f m sectors" % forest.sector_m)
    var ranges := func() -> Array: return sector_nodes(forest).map(func(n: GeometryInstance3D) -> Vector2: return Vector2(n.visibility_range_end,n.visibility_range_end_margin))
    var before: Array = ranges.call()
    MobileQuality.apply(game)
    var limited := sector_nodes(forest).filter(func(n: GeometryInstance3D) -> bool: return n.visibility_range_end > 0.0 and (old_look or "_far_" in n.name))
    check(limited.is_empty(),"phone limits: no far sector vanishes with distance (%d limited)" % limited.size())
    check(before == ranges.call(),"phone limits: the ranges of the batches are left alone")
    if old_look:
        game.queue_free()
        return
    the_warm_up_knows_the_trees(game.warmup,forest,2 if want.forest_detail else 1)
    check(cards_in_memory() == (KEPT if want.forest_detail else []) and forest.models.size() == (8 if want.forest_detail else 4),
        "the game loads the trees of a PC only on a PC %s" % [cards_in_memory()])
    game.winter.toggle()
    game.winter.advance(8.0,false)
    var snow := func() -> Array: return forest.levels.map(func(level: Dictionary) -> float: return level.material.get_shader_parameter("snow_cover"))
    var half: Array = snow.call()
    game.winter.toggle()
    game.winter.advance(1.0,false)
    game.winter.advance(1.0,false)
    check(half.min() > 0.3 and half.max() < 0.5 and snow.call().max() == 0.0,"snow lies on every level with the cover of the winter (%.2f) and melts with it" % half[0])
    # Here, unlike on a bare course, other parts of the game could still hold a tree of a PC.
    forest.apply_profile(profile(&"balanced"))
    check(cards_in_memory() == KEPT,"in the game: a PC profile has its trees")
    var pc_only := {"material":weakref(forest.levels[0].material),"shader":weakref(forest.levels[0].material.shader),
        "atlas":weakref(forest.levels[0].material.get_shader_parameter("atlas")),"fir":weakref(forest.models.fir_full),"birch":weakref(forest.models.birch_full)}
    game.graphics._made.clear() # the switch of the graphics holds the shader, so that it is made once; nothing else does
    forest.apply_profile(profile(&"mobile"))
    var left := pc_only.keys().filter(func(what: String) -> bool: return pc_only[what].get_ref() != null)
    check(left.is_empty() and cards_in_memory().is_empty(),"in the game: a phone profile after it leaves nothing of them %s %s" % [left,cards_in_memory()])
    game.queue_free()

## The warm-up lets go of its samples and keys, so the game is asked which shaders it knows, and a warm-up of its own, with
## new samples of the forest, for the formats.
func the_warm_up_knows_the_trees(warmup: Node, forest: Node, count: int) -> void:
    var shaders := {}
    for level: Dictionary in forest.levels:
        if not shaders.has(level.material.shader): shaders[level.material.shader] = []
        shaders[level.material.shader].append_array([forest.models["fir_"+level.name],forest.models["birch_"+level.name]])
    var keys := {}
    var own := ShaderWarmup.new()
    for shader: Shader in shaders: # instanced, with data of its own, no shadow
        keys[[shader.get_instance_id(),own._format(shaders[shader][0]),true,true,false]] = true
    check(forest.levels.all(func(level: Dictionary) -> bool: return warmup.has(level.material,true)),"the warm-up of the game was given every shader of the trees")
    # A sample is drawn metres from the camera: a tree of another distance would draw nothing there and compile nothing.
    var samples: Node3D = forest.warm_up_samples()
    own.add_tree(samples)
    var known := own._keys.keys().map(func(key: Array) -> Array: return key.slice(0,5)) # the rest says where a sample stands
    check(shaders.size() == count and known.size() == count and keys.keys().all(func(key: Array) -> bool: return key in known),"every shader of the trees is warmed up once, with the format of its trees: %d" % own._keys.size())
    own.free()
    var right := 0
    for node: MultiMeshInstance3D in samples.get_children():
        var material: ShaderMaterial = node.material_override
        right += int(node.multimesh.mesh in shaders.get(material.shader,[]) and material.get_shader_parameter("level_from") == 0.0 and material.get_shader_parameter("level_to") > 10.0)
    check(right == count and samples.get_child_count() == count,"the samples are drawn near the camera, each with a mesh of its shader")
    samples.free()

func _run() -> void:
    if not FileAccess.file_exists(Summary.PATH):
        check(false,"%s is missing: see tests/gfx_forest_fixture.gd" % Summary.PATH)
    else:
        reference = JSON.parse_string(FileAccess.get_file_as_string(Summary.PATH))
        sizes_per_profile()
        packages_without_pc_trees()
        await scatter_is_stable()
        await no_new_tree_colliders()
        if old_look:
            await old_trees_are_in_sectors()
        elif not CARDS.all(func(file: String) -> bool: return ResourceLoader.exists(file)):
            check(false,"the PC has its trees: %s" % [CARDS])
        else:
            await new_trees()
        await in_the_game()
    print("FAILURES %d" % failures)
    quit(int(failures > 0))

func new_trees() -> void:
    var course := await build(&"mobile")
    var forest: Node = course.get_node("Forest")
    var meshes := Meshes.new(check,course._prop)
    meshes.opaque_trees(forest.models)
    await every_tree_has_its_levels(course,&"mobile")
    crowns_are_in_their_boxes(forest,&"mobile")
    profiles_change_the_batches(forest)
    forest.apply_profile(profile(&"balanced"))
    meshes.trees_of_cards(forest.models)
    meshes.fit_their_boxes(forest.models)
    meshes.atlas(load(CARDS[1]))
    await every_tree_has_its_levels(course,&"balanced")
    crowns_are_in_their_boxes(forest,&"balanced")
    lod_boundaries(forest)
    the_rule_of_the_shader(forest)
    course.free()
