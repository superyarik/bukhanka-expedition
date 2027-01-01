extends SceneTree
## The grass tufts and ferns beside the roads: where they never stand, that a profile only thins them out,
## and that snow, wheels and a change of profile leave the rest of the world alone.
## Also run with `-- --mobile-quality`, `-- --gfx-profile=ultra` and `-- --gfx-disable=forest`.
## In --headless a MultiMesh keeps only its buffer: it is read here.
const Terrain = preload("res://expedition_terrain.gd")
const Summary = preload("res://tests/gfx_forest_summary.gd")
const GraphicsProfile = preload("res://graphics_profile.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const ShaderWarmup = preload("res://shader_warmup.gd")
const Layout = preload("res://exploration_layout.gd")
const TempleLayout = preload("res://lost_temple_layout.gd")
const StartRampLayout = preload("res://start_ramp_layout.gd")
const BusRoutes = preload("res://bus_routes.gd")
const BusSharks = preload("res://bus_sharks.gd")
const Taxi = preload("res://shark_taxi.gd")
const HaulRoutes = preload("res://haul_routes.gd")
const MODELS := "res://art/forest/undergrowth.glb"
const STRIDE := 20 # floats of an instance, as in a batch of trees
const ROOT := 0.5  # heights of a plant that its leaves go into the ground
const LANE := 4.0  # metres from the line of a road or of a bus route
const TILE := 16.0 # metres: the spots are looked up by squares
const PROBES := 12000 # points beside the roads that no rule has sorted out yet
var failures := 0
var old_look := GraphicsProfile.disabled("forest")

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func profile(id: StringName, web := false) -> Dictionary:
    return GraphicsProfile.resolve(id,false,web)

func build(id: StringName) -> Node3D:
    var course := Terrain.new()
    course.profile = profile(id)
    root.add_child(course)
    await physics_frame
    await physics_frame
    return course

func flat(p: Vector3) -> Vector2:
    return Vector2(p.x,p.z)

func batches(undergrowth: Node) -> Array:
    return undergrowth.find_children("*","MultiMeshInstance3D",false,false)

func ids(undergrowth: Node) -> Array:
    return batches(undergrowth).map(func(n: Node) -> int: return n.get_instance_id())

func buffers(undergrowth: Node) -> Array:
    return batches(undergrowth).map(func(n: MultiMeshInstance3D) -> PackedFloat32Array: return n.multimesh.buffer)

## One key for a spot: every number that the game gives it.
func names_of(spots: Array) -> Dictionary:
    var names := {}
    for spot: Dictionary in spots:
        names[[spot.kind,spot.foot,spot.height,spot.yaw,spot.tint]] = true
    return names

func numbers_per_profile() -> void:
    var want := {&"mobile":[0.25,25.0],&"balanced":[0.6,45.0],&"ultra":[1.0,60.0]}
    for id: StringName in want:
        var got := profile(id)
        check([got.get("grass_ratio"),got.get("grass_to_m")] == want[id],"%s: %.0f %% of the undergrowth, up to %.0f m" % [id,want[id][0]*100.0,want[id][1]])
        var web := profile(id,true)
        check([web.get("grass_ratio"),web.get("grass_to_m")] == want[&"mobile"],"%s in a browser has the undergrowth of a phone" % id)

## Points beside the roads and round the cordon, as wide as the undergrowth goes and wider.
func probe_points() -> Array:
    var points: Array = []
    var lines: Array = Terrain.map_paths()
    var chance := RandomNumberGenerator.new()
    chance.seed = 7
    for i in PROBES:
        var line: PackedVector2Array = lines[chance.randi()%lines.size()]
        var k := chance.randi()%(line.size()-1)
        var at := line[k].lerp(line[k+1],chance.randf())+Vector2.from_angle(chance.randf()*TAU)*chance.randf()*24.0
        points.append({"kind":&"fern" if i%2 == 0 else &"tuft","foot":Vector3(at.x,Terrain.sample(at.x,at.y),at.y)})
    return points

func tiles_of(spots: Array) -> Dictionary:
    var tiles := {}
    for spot: Dictionary in spots:
        var key := Vector2i((flat(spot.foot)/TILE).floor())
        if not tiles.has(key): tiles[key] = []
        tiles[key].append(spot)
    return tiles

## Those of the spots that stand nearer than `reach` to the line from a to b, `reach` up to TILE.
func close_to(tiles: Dictionary, a: Vector2, b: Vector2, reach: float) -> int:
    var found := 0
    var box := Rect2(a,Vector2.ZERO).expand(b).grow(reach)
    var first := Vector2i((box.position/TILE).floor())
    var last := Vector2i((box.end/TILE).floor())
    for x in range(first.x,last.x+1):
        for y in range(first.y,last.y+1):
            for spot: Dictionary in tiles.get(Vector2i(x,y),[]):
                var p := flat(spot.foot)
                found += int(p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b)) < reach)
    return found

func only(spots: Array, kind: StringName) -> Array:
    return spots.filter(func(spot: Dictionary) -> bool: return spot.kind == kind)

## Every rule counts the spots that break it. Asked about points that nobody has sorted out, it must find some.
func rules(game: Node3D) -> Dictionary:
    var course: Node3D = game.course
    var by_place := func(forbidden: Callable) -> Callable:
        return func(spots: Array) -> int: return spots.filter(func(spot: Dictionary) -> bool: return forbidden.call(flat(spot.foot))).size()
    var by_lines := func(lines: Array, reach: float) -> Callable: # [from, to]
        return func(spots: Array) -> int:
            var tiles := tiles_of(spots)
            return lines.reduce(func(sum: int, line: Array) -> int: return sum+close_to(tiles,line[0],line[1],reach),0)
    var roads: Array = []
    for line: PackedVector2Array in Terrain.map_paths()+BusRoutes.ROUTES.map(func(route: Dictionary) -> PackedVector2Array: return BusRoutes.line(route.number,Terrain)):
        for i in line.size()-1:
            roads.append([line[i],line[i+1]])
    var stops: Array = []
    var sharks: Array = game.taxi.waiting.map(func(shark: Node3D) -> Array: return [flat(shark.global_position),flat(shark.global_position)])
    for stop: Dictionary in BusRoutes.STOPS.values():
        var post := BusRoutes.sign_point(stop)
        stops.append([post-Vector2(sin(stop.yaw),cos(stop.yaw))*2.3,BusRoutes.queue_point(stop,3)]) # from the end of the bench
        for i in 3:
            sharks.append([BusSharks.exit_point(stop,i),BusSharks.exit_point(stop,i)])
        for i in 4:
            sharks.append([BusRoutes.queue_point(stop,i),BusRoutes.queue_point(stop,i)])
    for stop: Dictionary in Taxi.STOPS:
        var side := Vector2(cos(stop.yaw),-sin(stop.yaw))
        var along := Vector2(sin(stop.yaw),cos(stop.yaw))*1.55 # half of the shelter
        stops.append([stop.park+side*stop.curb-along,stop.park+side*stop.curb+along])
    var boards: Array = []
    for label: Label3D in game.find_children("*","Label3D",true,false):
        if absf(label.global_basis.z.y) > 0.5 or game.car.is_ancestor_of(label): # painted on the ground
            continue
        var half := flat(label.global_basis.x)*label.get_aabb().size.x*0.5
        boards.append([flat(label.global_position)-half,flat(label.global_position)+half])
    var cargo: Array = game.trailer_rig.trailers.map(func(trailer: Node3D) -> Array: return [flat(trailer.global_position),flat(trailer.global_position)])
    var walls: Array = []
    for body: Node in game.get_tree().get_nodes_in_group("SceneryCollision"):
        for shape: Node in body.find_children("*","CollisionShape3D",true,false) if course.is_ancestor_of(body) else []:
            if shape.shape is BoxShape3D:
                walls.append([shape.global_transform.affine_inverse(),shape.shape.size*0.5])
    var space := game.get_world_3d().direct_space_state
    var zones := HaulRoutes.TRAILER_ROUTES.map(func(route: Dictionary) -> Array: return [route.center,route.yaw,HaulRoutes.ZONE_SIZE])
    zones.append_array(HaulRoutes.GIFT_STOPS.map(func(stop: Dictionary) -> Array: return [stop.center,stop.yaw,HaulRoutes.GIFT_ZONE_SIZE]))
    return {
        "bare ground, by grass_coverage":by_place.call(func(p: Vector2) -> bool: return Terrain.grass_coverage(p.x,p.y) == 0.0),
        "slopes of more than 30 degrees":func(spots: Array) -> int:
            var steep := 0
            for spot: Dictionary in spots:
                var hit := ground_under(space,spot.foot)
                steep += int(not hit.is_empty() and hit.normal.y < cos(deg_to_rad(31.0)))
            return steep,
        "water":func(spots: Array) -> int:
            return spots.filter(func(spot: Dictionary) -> bool: return course.water_y_at_contact(spot.foot-Vector3.UP*0.05) != -INF).size(),
        "lanes and route lines, 4 m":by_lines.call(roads,LANE),
        "the start ramp":by_place.call(StartRampLayout.keep_clear),
        "the temple and the dig":by_place.call(TempleLayout.keep_clear),
        "stops, 3 m":by_lines.call(stops,3.0),
        "signs, 2 m":by_lines.call(boards,2.0),
        "signs, 4 m for a fern":func(spots: Array) -> int: return by_lines.call(boards,4.0).call(only(spots,&"fern")),
        "places to load and unload":by_place.call(func(p: Vector2) -> bool: return zones.any(func(zone: Array) -> bool: return HaulRoutes.inside(zone[0],zone[1],zone[2],p))),
        "the yard of the trailers":by_place.call(Terrain.TowYardLayout.footprint),
        "the wash and the mud":by_place.call(Terrain.WashLayout.footprint),
        "the clay climb":by_place.call(Terrain.ClayClimb.footprint),
        "the drift pad":by_place.call(Terrain.DriftLayout.footprint),
        "the hangar and its pad":by_place.call(Terrain.HangarLayout.footprint),
        "town, track, ford, quarry, station, cardboard":by_place.call(func(p: Vector2) -> bool: return Layout.feature_mask(p) > 0.0),
        "walls, 0.5 m":func(spots: Array) -> int:
            return spots.filter(func(spot: Dictionary) -> bool: return walls.any(func(wall: Array) -> bool:
                var local: Vector3 = (wall[0]*(spot.foot+Vector3.UP*0.6)).abs()
                return local.x < wall[1].x+0.5 and local.y < wall[1].y+0.6 and local.z < wall[1].z+0.5)).size(),
        "cargo, 2.5 m":by_lines.call(cargo,2.5),
        "sharks, 2.5 m":by_lines.call(sharks,2.5),
    }

## The ground as it is drawn, or whatever covers it; the course is up to half a metre off it between its corners.
func ground_under(space: PhysicsDirectSpaceState3D, p: Vector3) -> Dictionary:
    return space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*30.0,p-Vector3.UP*3.0))

func grass_keeps_out(game: Node3D) -> void:
    var undergrowth: Node = game.course.get_node("Undergrowth")
    undergrowth.apply_profile(profile(&"ultra"))
    var spots: Array = undergrowth.spots()
    var probes := probe_points()
    var all := rules(game)
    check(spots.size() > 5000,"grass_keeps_out: %d plants on ultra, %d of them ferns" % [spots.size(),only(spots,&"fern").size()])
    for rule: String in all:
        var broken: int = all[rule].call(spots)
        var caught: int = all[rule].call(probes)
        check(broken == 0 and caught > 0,"grass_keeps_out: %s: %d plants (of %d points beside the roads the rule finds %d)" % [rule,broken,PROBES,caught])
    var space := game.get_world_3d().direct_space_state
    var hanging := 0
    var off: Array[float] = []
    var covered := 0
    for spot: Dictionary in spots:
        var hit := ground_under(space,spot.foot)
        if hit.is_empty() or not hit.collider.has_meta("winter_ground"):
            covered += 1
            continue
        off.append(absf(hit.position.y-spot.foot.y))
        hanging += int(spot.foot.y-hit.position.y > ROOT*spot.height)
    off.sort()
    check(covered == 0,"nothing stands over a plant: %d" % covered)
    check(off[floori(off.size()*0.98)] < 0.1 and hanging < spots.size()*0.005,"the plants stand on the ground that is drawn: 98 %% within %.3f m, %d with their roots in the air" % [off[floori(off.size()*0.98)],hanging])

func a_ratio_thins_out() -> void:
    var course := await build(&"ultra")
    var undergrowth: Node = course.get_node("Undergrowth")
    var all: Array = undergrowth.spots()
    var again := await build(&"ultra")
    check(all == again.get_node("Undergrowth").spots() and buffers(undergrowth) == buffers(again.get_node("Undergrowth")),"a second build plants the same %d" % all.size())
    again.free()
    var lower := names_of(all)
    check(lower.size() == all.size(),"no two plants in one place")
    for id: StringName in [&"balanced",&"mobile"]:
        var fresh := await build(id)
        var spots: Array = fresh.get_node("Undergrowth").spots()
        fresh.free()
        var share: float = float(spots.size())/all.size()
        check(lower.has_all(names_of(spots).keys()),"%s: its %d plants are among those of the profile above" % [id,spots.size()])
        check(absf(share-profile(id).grass_ratio) < 0.03,"%s: %.1f %% of them, asked for %.0f" % [id,share*100.0,profile(id).grass_ratio*100.0])
        undergrowth.apply_profile(profile(id))
        check(undergrowth.spots() == spots,"%s: the same after a change of profile as after a build" % id)
        lower = names_of(spots)
    var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Summary.PATH))
    check(JSON.parse_string(JSON.stringify(Summary.collider_summary(course))) == reference.colliders,"no new collider")
    course.free()

func batches_and_meshes(id: StringName) -> void:
    var want := profile(id)
    var course := await build(id)
    var undergrowth: Node = course.get_node("Undergrowth")
    var seen := 0
    var wrong := 0
    var outside := 0
    var short := 0
    var triangles := {}
    var tree: Mesh = course.get_node("Forest").models.fir_near
    for node: MultiMeshInstance3D in batches(undergrowth):
        var material: ShaderMaterial = node.material_override
        var mesh: ArrayMesh = node.multimesh.mesh
        wrong += int(node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or material.shader.resource_path != "res://foliage.gdshader"
            or mesh.surface_get_format(0) != tree.surface_get_format(0) or not node.multimesh.use_custom_data or not node.multimesh.use_colors
            or material.get_shader_parameter("level_from") != 0.0 or material.get_shader_parameter("level_to") != want.grass_to_m)
        triangles[String(node.name).get_slice("_",0)] = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3
        var box := node.multimesh.custom_aabb
        var buffer := node.multimesh.buffer
        for i in node.multimesh.instance_count:
            var d := buffer.slice(i*STRIDE,(i+1)*STRIDE)
            var foot := Vector3(d[3],d[7],d[11])
            var height := Vector3(d[1],d[5],d[9]).length()
            outside += int(not box.encloses(AABB(foot-Vector3(1.2,0.3,1.2)*height,Vector3(2.4,1.3,2.4)*height)))
            short += int(node.visibility_range_end < want.grass_to_m+foot.distance_to(box.get_center()))
            seen += 1
    check(seen == undergrowth.spots().size() and seen > 1000,"%s: every one of %d plants is once in %d batches" % [id,seen,batches(undergrowth).size()])
    check(wrong == 0,"%s: the shader and the vertices of the opaque trees, no shadow, drawn up to %.0f m" % [id,want.grass_to_m])
    check(outside == 0 and short == 0,"%s: the box of a batch holds its plants (%d out), and it is drawn as long as one of them is (%d short)" % [id,outside,short])
    var most := {"tuft":40,"fern":60} if want.forest_detail else {"tuft":14,"fern":24}
    check(triangles.keys().size() == 2 and triangles.tuft <= most.tuft and triangles.fern <= most.fern,"%s: triangles %s, at most %s" % [id,triangles,most])
    var strange := 0
    var off: Array[float] = [] # red, green and blue together
    for spot: Dictionary in undergrowth.spots():
        strange += int(spot.height < 0.199 or spot.height > (0.601 if spot.kind == &"fern" else 0.451))
        var ground: Color = Terrain._ground_color(spot.foot.x,spot.foot.z)
        off.append(absf(spot.tint.r-ground.r)+absf(spot.tint.g-ground.g)+absf(spot.tint.b-ground.b))
    off.sort()
    check(strange == 0,"%s: tufts are 0.2 to 0.45 m high, ferns up to 0.6 m" % id)
    check(off[off.size()/2] < 0.13,"%s: a plant has about the colour of the ground there: %.2f off in the middle case" % [id,off[off.size()/2]])
    course.free()

## Every package has the plants, and they bring no picture and no shader.
func packages_need_nothing_new() -> void:
    var presets := ConfigFile.new()
    presets.load("res://export_presets.cfg")
    var without: Array = []
    for section: String in presets.get_sections():
        if presets.has_section_key(section,"exclude_filter"):
            for filter: String in str(presets.get_value(section,"exclude_filter")).split(",",false):
                if MODELS.trim_prefix("res://").matchn(filter.strip_edges()): without.append(presets.get_value(section,"name"))
    check(without.is_empty(),"the plants are in every package %s" % [without])
    var other := Array(ResourceLoader.get_dependencies(MODELS))
    check(ResourceLoader.exists(MODELS) and other.is_empty(),"and need no other file %s" % [other])

func snow_covers_it(game: Node3D) -> void:
    var undergrowth: Node3D = game.course.get_node("Undergrowth")
    var first := ids(undergrowth)
    var material: ShaderMaterial = batches(undergrowth)[0].material_override
    game.winter.toggle()
    game.winter.advance(8.0,false)
    check(undergrowth.visible and is_equal_approx(material.get_shader_parameter("snow_cover"),game.winter.cover) and game.winter.cover > 0.3,"snow lies on the plants with the cover of the winter: %.2f" % game.winter.cover)
    game.winter.advance(30.0,false)
    check(game.winter.cover == 1.0 and not batches(undergrowth).any(func(n: Node3D) -> bool: return n.is_visible_in_tree()),"nothing of it is drawn when the snow lies fully")
    undergrowth.apply_profile(profile(&"ultra"))
    check(not undergrowth.visible,"nor after a change of profile in winter")
    undergrowth.apply_profile(profile(&"mobile"))
    first = ids(undergrowth)
    game.winter.toggle()
    game.winter.advance(1.0,false)
    game.winter.advance(1.0,false)
    material = batches(undergrowth)[0].material_override
    check(game.winter.cover == 0.0 and undergrowth.visible and material.get_shader_parameter("snow_cover") == 0.0
        and material.get_shader_parameter("level_to") == profile(&"mobile").grass_to_m,"after the thaw it stands as before")
    check(first == ids(undergrowth),"no change of weather batches it again")

## Low, but not leaning: the normals of a plant follow "up", and a leaning one gets dark.
func flat_ones(undergrowth: Node) -> Array:
    return undergrowth.spots().filter(func(spot: Dictionary) -> bool: return spot.height < 0.15 and spot.up.y > 0.99)

## Width by height of every instance where the two are not the same.
func widths(parent: Node) -> Array:
    var found: Array = []
    for node: MultiMeshInstance3D in parent.find_children("*","MultiMeshInstance3D",true,false):
        var d := node.multimesh.buffer
        for i in range(0,d.size(),STRIDE):
            var of_height := Vector3(d[i],d[i+4],d[i+8]).length()/Vector3(d[i+1],d[i+5],d[i+9]).length()
            if absf(of_height-1.0) > 0.001:
                found.append(of_height)
    return found

func wheels_press_it(game: Node3D) -> void:
    var undergrowth: Node = game.course.get_node("Undergrowth")
    undergrowth.apply_profile(profile(&"ultra"))
    var before := buffers(undergrowth)
    var spots: Array = undergrowth.spots().filter(func(spot: Dictionary) -> bool: return Terrain.grass_coverage(spot.foot.x,spot.foot.z) > 0.8)
    var tracks: Node3D = game.grass_tracks
    var row := func(at: Vector3) -> Dictionary: return tracks._section(at,Vector3.UP,Vector3.RIGHT,0.3,Color.WHITE,0.5)
    var lane: Array[Vector3] = []
    for i in 9:
        lane.append(spots[spots.size()/2].foot+Vector3(0.0,0.0,(i-4)*0.49))
    for i in 8:
        tracks._store(row.call(lane[i]),row.call(lane[i+1]))
    var pressed := flat_ones(undergrowth)
    var near := func(spot: Dictionary) -> float: return lane.slice(1).map(func(at: Vector3) -> float: return flat(at).distance_to(flat(spot.foot))).min()
    var hit: Array = undergrowth.spots().filter(func(spot: Dictionary) -> bool: return near.call(spot) < 0.35)
    var wide := widths(undergrowth)
    check(widths(game.course.get_node("Forest")).is_empty() and wide.size() == pressed.size() and wide.all(func(of_height: float) -> bool: return absf(of_height-5.0) < 0.01),
        "trees and standing plants are as wide as high, flat ones keep their width: the wind of foliage.gdshaderinc counts in it")
    check(hit.size() > 0 and pressed == hit,"every plant within 0.35 m of a track lies flat and still takes the light from above, and no other: %d" % pressed.size())
    tracks.clear_all()
    check(buffers(undergrowth) == before,"clear_all() of the tracks stands them up again as they were")
    var ruts: Node3D = game.winter.tracks
    ruts.clear_all()
    check(buffers(undergrowth) == before,"and there is nothing to do without a track")
    undergrowth.set_snow(1.0)
    ruts._store(row.call(lane[3]),row.call(lane[4]))
    undergrowth.set_snow(0.0)
    check(flat_ones(undergrowth).size() > 0,"the ruts in the snow press it too, under full snow as well")
    ruts.clear_all()
    check(flat_ones(undergrowth).size() > 0,"the thaw does not stand up what the wheels have pressed")
    # Standing buffers put in by hand stay, if nothing is uploaded.
    var nodes := batches(undergrowth)
    for i in nodes.size():
        nodes[i].multimesh.buffer = before[i]
    tracks._store(row.call(lane[3]),row.call(lane[4]))
    check(buffers(undergrowth) == before,"a second wheel in the same track uploads nothing")
    undergrowth.apply_profile(profile(&"mobile"))
    undergrowth.apply_profile(profile(&"ultra"))
    check(buffers(undergrowth) == before,"pressed on ultra, phone, ultra: all plants stand as before the wheels came")

func profiles_change(game: Node3D) -> void:
    var undergrowth: Node = game.course.get_node("Undergrowth")
    undergrowth.apply_profile(profile(&"mobile"))
    var first := ids(undergrowth)
    var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
    var plants := buffers(undergrowth)
    undergrowth.apply_profile(profile(&"mobile"))
    check(first == ids(undergrowth),"the same profile keeps the same nodes")
    undergrowth.apply_profile(profile(&"ultra"))
    var pc := batches(undergrowth)[0] as MultiMeshInstance3D
    var gone := [weakref(pc.material_override),weakref(pc.multimesh),weakref(pc.multimesh.mesh)]
    check(undergrowth.spots().size() > plants.size(),"phone, PC: more of it")
    pc = null
    undergrowth.apply_profile(profile(&"mobile"))
    check(ids(undergrowth).size() == first.size() and buffers(undergrowth) == plants and nodes == Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
        "phone, PC, phone: the same plants in as many batches (%d), no node waits to be freed" % first.size())
    check(gone.all(func(one: WeakRef) -> bool: return one.get_ref() == null),"phone, PC, phone: no batch, material or mesh of the PC stays")

func in_the_game() -> void:
    var game: Node3D = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    for i in 30:
        await physics_frame
    if old_look:
        check(not game.course.has_node("Undergrowth"),"--gfx-disable=forest: no undergrowth")
        game.queue_free()
        return
    var undergrowth: Node = game.course.get_node("Undergrowth")
    var want: Dictionary = game._graphics_profile()
    check(undergrowth.spots().size() > 1000 and batches(undergrowth)[0].material_override.get_shader_parameter("level_to") == want.grass_to_m,"the game plants for its profile, %s: %d" % [want.id,undergrowth.spots().size()])
    var ranges := func() -> Array: return batches(undergrowth).map(func(n: GeometryInstance3D) -> Vector2: return Vector2(n.visibility_range_end,n.visibility_range_end_margin))
    var before: Array = ranges.call()
    MobileQuality.apply(game)
    check(before == ranges.call(),"phone limits: the ranges of the batches are left alone")
    var batch: MultiMeshInstance3D = batches(undergrowth)[0]
    var warmed := ShaderWarmup.new() # the one of the game has let go of its keys
    var samples: Node3D = game.course.get_node("Forest").warm_up_samples()
    warmed.add_tree(samples)
    check(game.warmup.has(batch.material_override,true) and warmed._keys.keys().any(func(key: Array) -> bool: return key.slice(0,5) == [batch.material_override.shader.get_instance_id(),warmed._format(batch.multimesh.mesh),true,true,false]),"the warm-up of the trees compiles all that it needs")
    samples.free()
    warmed.free()
    batch = null
    grass_keeps_out(game)
    wheels_press_it(game)
    profiles_change(game)
    snow_covers_it(game)
    game.queue_free()

func _run() -> void:
    if not old_look:
        numbers_per_profile()
        packages_need_nothing_new()
        await a_ratio_thins_out()
        await batches_and_meshes(&"mobile")
        await batches_and_meshes(&"ultra")
    await in_the_game()
    print("FAILURES %d" % failures)
    quit(int(failures > 0))
