extends SceneTree
## Trees are batched by sectors: nothing stands elsewhere than in 0.39.0, and a profile only changes the sectors.
## Also run with `-- --mobile-quality`. In --headless a MultiMesh keeps only its buffer: it is read here.
const Terrain = preload("res://expedition_terrain.gd")
const Summary = preload("res://tests/gfx_forest_summary.gd")
const GraphicsProfile = preload("res://graphics_profile.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const PROFILES: Array[StringName] = [&"mobile",&"balanced",&"ultra"]
const REACH := 2.0 # metres: how far a crown of a birch stands aside of its trunk, with room
var failures := 0
var reference: Dictionary = {}

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func profile(id: StringName) -> Dictionary:
    return GraphicsProfile.resolve(id,false,false)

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

func trees_are_in_sectors() -> void:
    var course := await build(&"mobile")
    var forest: Node = course.get_node_or_null("Forest")
    check(forest != null,"the course has a forest")
    if forest == null:
        course.free()
        return
    var trees: Array = forest.trees.map(func(t: Array) -> Array: return [String(t[0]),t[1].x,t[1].z,t[2]])
    check(same(Summary.tree_summary(trees),reference.trees),"the trees of 0.39.0: %d" % trees.size())
    var size := float(profile(&"mobile").forest_sector_m)
    check(PROFILES.all(func(id: StringName) -> bool: return is_equal_approx(float(profile(id).forest_sector_m),96.0)),
        "sectors of 96 m in every profile")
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

## In the game the size comes with the first build, and the limits of a phone leave the forest alone:
## a sector may be smaller than MobileQuality.HUGE, and in flight it must show at 300 m and at 560 m.
func in_the_game() -> void:
    var game: Node3D = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    for i in 30:
        await physics_frame
    check(not game.course.profile.is_empty(),"lab.gd hands the course its profile before the build")
    var forest: Node = game.course.get_node_or_null("Forest")
    check(forest != null,"the game has a forest")
    if forest != null:
        var size := float(profile(&"mobile" if MobileQuality.wanted() else &"balanced").forest_sector_m)
        check(strays(forest,size) == 0 and forest.sector_count > 1,"the game builds %.0f m sectors" % size)
        MobileQuality.apply(game)
        var limited := sector_nodes(forest).filter(func(n: GeometryInstance3D) -> bool: return n.visibility_range_end > 0.0)
        check(limited.is_empty(),"phone limits: no sector vanishes with distance (%d limited)" % limited.size())
    game.queue_free()

func _run() -> void:
    if not FileAccess.file_exists(Summary.PATH):
        check(false,"%s is missing: see tests/gfx_forest_fixture.gd" % Summary.PATH)
    else:
        reference = JSON.parse_string(FileAccess.get_file_as_string(Summary.PATH))
        await scatter_is_stable()
        await no_new_tree_colliders()
        await trees_are_in_sectors()
        await in_the_game()
    print("FAILURES %d" % failures)
    quit(int(failures > 0))
