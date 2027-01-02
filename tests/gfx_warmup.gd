extends SceneTree
## Shader warm-up: the materials of the effects that show up later are registered, and the warm-up
## leaves no trace. Headless has no renderer: the run must end here without waiting for frames.
const ShaderWarmup = preload("res://shader_warmup.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const VanVariants = preload("res://van_variants.gd")
const GraphicsProfile = preload("res://graphics_profile.gd")
const WebShaders = preload("res://web_shaders.gd")
const MOST_SHADERS := 22 # of a phone; before a new one look for a material with the same flags. One is the unlit far rock
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

## The shaders of the surfaces of the body model, as the warm-up tells them apart. Without the glass: only the driven
## van has the clear one of `_apply_cabin_glass`.
func _paint_shaders(body: Node3D) -> Dictionary:
    var shaders := {}
    for part: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
        for i in part.mesh.get_surface_count() if part.mesh is ArrayMesh else 0:
            if part.get_active_material(i)!=null and part.get_active_material(i).resource_name!="Clear glazing":
                shaders[ShaderWarmup._shader_of(part.get_active_material(i))] = true
    return shaders

## What `root` and the nodes under it draw and the warm-up does not know, in the way it is drawn: one by one or many at once.
func _missing(warmup: Node, root_node: Node) -> Array:
    var all := ShaderWarmup.new()
    all.add_tree(root_node)
    var list := all._samples.filter(func(sample: Dictionary) -> bool: return not warmup.has(sample.wears,sample.instanced))
    all.free()
    return list.map(func(sample: Dictionary) -> String: return "%s %s" % ["many" if sample.instanced else "one",
        _flags(sample.wears) if sample.wears is BaseMaterial3D else str(ShaderWarmup._shader_of(sample.wears)) if sample.wears is Label3D else sample.wears.shader.resource_path])

## The flags that a new material does not have.
func _flags(material: Material) -> String:
    var plain := StandardMaterial3D.new()
    return ", ".join(material.get_property_list().filter(func(property: Dictionary) -> bool:
        return property.type in [TYPE_BOOL,TYPE_INT] and plain.get(property.name)!=material.get(property.name)).map(
        func(property: Dictionary) -> String: return "%s=%s" % [property.name,material.get(property.name)]))

## Things whose shader the walk cannot tell, and why that is fine: path in the world -> reason.
const COMES_LATER := {
    "Atmosphere/Haze_*": "the mesh of a patch comes with its first haze; atmosphere_fx.gd draws the material at the start",
}

## What the walk over `root_node` cannot tell a shader of: see `_walk` of the warm-up.
func _unseen(root_node: Node) -> Array:
    var list := []
    var walk := ShaderWarmup.new()
    walk._walk(root_node,func(_wears: Object, _mesh: Mesh, _instanced: bool, _custom: bool, _shadow: bool, _lit: bool) -> void: pass,
        func(node: Node, why: String) -> void:
            var path := String(root_node.get_path_to(node))
            if not COMES_LATER.keys().any(func(known: String) -> bool: return path.match(known)):
                list.append("%s %s" % [path,why]))
    walk.free()
    return list

## What the walk cannot tell, it says: nothing is passed over in silence.
func _walk_sees_or_says() -> void:
    var scene := Node3D.new()
    root.add_child(scene)
    var passes: Array[StandardMaterial3D] = []
    for i in 3:
        passes.append(StandardMaterial3D.new())
    passes[1].cull_mode = BaseMaterial3D.CULL_FRONT
    passes[2].rim_enabled = true
    passes[0].next_pass = passes[1]
    passes[1].next_pass = passes[2]
    var things := {"Box":MeshInstance3D.new(),"Bare":MeshInstance3D.new(),"Later":MeshInstance3D.new(),"Sparks":GPUParticles3D.new(),"Picture":Sprite3D.new(),"Tiles":GridMap.new()}
    for title: String in things:
        things[title].name = title
        scene.add_child(things[title])
    things.Box.mesh = BoxMesh.new()
    things.Box.material_override = passes[0]
    things.Bare.mesh = BoxMesh.new()
    var known := ShaderWarmup.new()
    known.add_kinds(scene)
    check(passes.all(func(material: Material) -> bool: return known.has(material)),"the walk takes the passes after a material too: %s" % [passes.map(known.has)])
    known.free()
    var unseen := _unseen(scene)
    check(unseen.size()==5 and ["Bare","Later","Sparks","Picture","Tiles"].all(func(title: String) -> bool: return unseen.any(func(line: String) -> bool: return line.begins_with(title+" "))),
        "the walk says what it cannot tell: %s" % [unseen])
    scene.free()

## A flag that an object hides while its feature is off is a flag too.
func _every_flag_counts() -> void:
    for change: Array in [[&"transparency",BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR,&"alpha_antialiasing_mode",BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE],
        [&"heightmap_enabled",true,&"heightmap_min_layers",3],[&"heightmap_enabled",true,&"heightmap_max_layers",40]]:
        var plain := StandardMaterial3D.new()
        plain.set(change[0],change[1])
        var other: StandardMaterial3D = plain.duplicate()
        other.set(change[2],change[3])
        check(ShaderWarmup._shader_of(plain)!=ShaderWarmup._shader_of(other),"another %s is another shader" % change[2])

signal picture

class Warnings extends Logger:
    var seen := PackedStringArray()
    func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String, _notify: bool, _type: int, _traces: Array[ScriptBacktrace]) -> void:
        seen.append(rationale if rationale else code)

## An error in the middle, or a picture that never comes, must not leave the cover and the pause for good. A weak phone
## that needs long is not stuck: only the time without a picture counts.
func _stuck_warm_up_lets_go(game: Node3D) -> void:
    var log := Warnings.new()
    OS.add_logger(log)
    var below: int = game.chase.get_child_count()
    var stuck := ShaderWarmup.new()
    game.add_child(stuck)
    var idle := stuck.is_processing()
    stuck.draws = true
    stuck.frame_drawn = picture
    stuck.patience = 0.5
    stuck.add(StandardMaterial3D.new(),BoxMesh.new())
    var ended := [0]
    stuck.run(game.chase)
    stuck.finished.connect(func() -> void: ended[0] += 1)
    check(stuck.running and paused and stuck.get_child_count()==1,"the warm-up waits for a picture that never comes")
    for i in 600:
        if not stuck.running: break
        await process_frame
    check(stuck.done and not stuck.running and ended[0]==1 and not paused and stuck.get_child_count()==0 and game.chase.get_child_count()==below,
        "after a while without a picture the game goes on: no cover, no pause, no samples")
    check(log.seen.size()==1 and not idle and not stuck.is_processing(),"with one warning, and nobody watches any longer: %s" % [log.seen])
    picture.emit() # comes after all
    await process_frame
    check(ended[0]==1 and not paused and log.seen.size()==1,"a picture that comes after all breaks nothing")
    var slow := ShaderWarmup.new()
    game.add_child(slow)
    slow.draws = true
    slow.frame_drawn = picture
    slow.patience = 0.5
    for i in ShaderWarmup.PER_FRAME*2+1: # more than one picture holds
        var material := ShaderMaterial.new()
        material.shader = Shader.new()
        slow.add(material,BoxMesh.new())
    slow.run(game.chase)
    var pictures := 0
    while slow.running and pictures<20:
        for i in 36: # 0.3 s
            await process_frame
        pictures += 1
        picture.emit()
        await process_frame
    check(slow.done and pictures==4 and log.seen.size()==1,"a slow warm-up of %.1f s is drawn to its end: %d pictures, %s" % [pictures*0.3,pictures,log.seen])
    var broken := ShaderWarmup.new()
    game.add_child(broken)
    broken.draws = true
    broken.frame_drawn = picture
    broken.add(StandardMaterial3D.new(),BoxMesh.new())
    broken.run(game.chase)
    for node: Node in game.chase.get_children().slice(below):
        node.free()
    var waited := broken.running and paused
    Engine.print_error_messages = false
    picture.emit() # the first of two, and the next line of `_draw` is a script error
    Engine.print_error_messages = true
    check(waited and broken.done and not broken.running and not paused and broken.get_child_count()==0,"after an error in the middle the game goes on at once")
    OS.remove_logger(log)
    broken.free()
    stuck.free()
    slow.free()

func _run() -> void:
    var game: Node3D = load("res://lab.tscn").instantiate()
    var asked_page := []
    var page := WebShaders.page
    WebShaders.page = func(question: String) -> Variant:
        asked_page.append([question.get_slice("(",0),game.course!=null])
        return 0
    root.add_child(game)
    WebShaders.page = page
    # A phone builds the shaders while the game builds its world: it must know which ones before that, and not later.
    check(asked_page==[["remember",false],["choose",false],["hand",false]],"the page hears of the graphics and then that the world comes: %s" % [asked_page])
    current_scene = game
    # A phone's browser opens the pages of the map under the cover, here the test does it: the drive starts without them.
    if ShaderWarmup.wanted():
        game._show_map(true,2)
    await ticks(20)
    check(not game.full_map and not game.map_popup.visible,"the drive starts with the map closed")
    var warmup: Node = game.warmup
    check(warmup.count>=4,"the game warms its materials at the start: %d samples" % warmup.count)
    check(warmup.done==MobileQuality.wanted(),"a phone profile draws the warm-up, a PC does not: its start is not delayed")
    check(ShaderWarmup.wanted(true) and ShaderWarmup.wanted(false)==MobileQuality.wanted(),"a browser draws it too, with any profile")
    check(not paused and warmup.get_child_count()==0,"the warm-up is over: the tree runs, no samples or cover left")
    check(warmup._samples.is_empty(),"the warm-up holds no material and no mesh, whether it has run or never will")
    check(warmup.has(game.winter.snow.mesh.material),"snow flakes are registered")
    check(warmup.has(game.winter.snow_mat)==GraphicsProfile.disabled("ground"),
        "the winter ground material is warmed up only without the new ground, which shows the snow itself")
    check(warmup.has(game.winter.tracks.mat) and warmup.has(game.grass_tracks.mat),"snow ruts and grass tracks are registered")
    for part: String in ["WaterDrops","FoamRipples"]:
        var spray: Mesh = game.wet_fx.get_node(part).multimesh.mesh
        check(warmup.has(spray.surface_get_material(0)),"ford spray is registered: "+part)
    check(warmup.has(game.drift_smoke.puffs[0].mesh.surface_get_material(0)),"tyre smoke is registered")
    check(warmup.has(game.grime.coat),"the mud on the van is registered")
    # At the van: the hover kit with its smoke, the clods of both kinds, the dust and the smoke.
    for what: Node in [game.flight.fx,game.flight.smoke,game.mud_fx,game.wet_fx,game.vehicle_fx]:
        var missing := _missing(warmup,what)
        check(missing.is_empty(),"what shows up at the van is registered: %s %s" % [what.name,missing])
    if ShaderWarmup.wanted():
        var missing := _missing(warmup,game)
        check(missing.is_empty(),"each kind of material in the world is registered: %s" % [missing])
        check(warmup._shaders.size()<=MOST_SHADERS,"the world keeps to few shaders, a new lit one costs a weak phone 2 s: %d" % warmup._shaders.size())
    # A browser has the shaders ready from a list in its page (tools/web/), so a few new ones at once do not hold its picture.
    check(game._warmed_world(false)==[game],"an app warms the whole world")
    var browser := ShaderWarmup.new()
    for part: Node in game._warmed_world(true):
        browser.add_kinds(part)
    var racks: Array = game.course.get_node("MountainHangar").find_children("Fixtures_*","MultiMeshInstance3D",true,false)
    check(racks.size()>=5 and racks.all(func(rack: Node) -> bool: return _missing(browser,rack).is_empty()) and _missing(browser,game.hauls).is_empty(),
        "a browser warms the racks of the hangar and the marks of the hauls, which come into sight together at the first take-off: %d" % racks.size())
    var temple: Node3D = game.course.get_node("LostTemple")
    check(_missing(browser,temple.get_node("Flame")).is_empty() and _missing(browser,temple.get_node("Glyphs")).is_empty(),
        "and the fire and the writing of the temple, which hold the picture from the air and at its door")
    check(not _missing(browser,game).is_empty(),"and not the whole world: %d samples" % browser.count)
    browser.free()
    # The van is not registered: the warm-up draws the start view, so its paint is compiled there.
    # Every other van and paint must then ask for the same shaders, on a phone without the baked shade.
    var start := _paint_shaders(game.body_art)
    check(game.body_art.is_visible_in_tree() and not start.is_empty(),"the van stands in the start view: %d paint shaders" % start.size())
    var bodies: Array = [game.garage.parked[0],game.mountain_fleet.stock_art]
    for body: Node3D in bodies:
        check(_paint_shaders(body).keys().all(func(shader: Variant) -> bool: return start.has(shader)),
            "%s needs no shader of its own" % body.name)
    for paint in 4:
        VanVariants.decorate(game.body_art,game.garage.wheels,game.taxi.door_art,paint)
        check(_paint_shaders(game.body_art).keys().all(func(shader: Variant) -> bool: return start.has(shader)),
            "paint %d needs no shader of its own" % paint)
    var shaded := 0
    for part: MeshInstance3D in game.body_art.find_children("*","MeshInstance3D",true,false):
        for i in part.mesh.get_surface_count() if part.mesh is ArrayMesh else 0:
            var material := part.get_active_material(i) as StandardMaterial3D
            # The colours of the cabin are its paint, not a shade.
            shaded += int(material!=null and material.resource_name!="cabin" and part.mesh.surface_get_format(i)&Mesh.ARRAY_FORMAT_COLOR!=0 and material.vertex_color_use_as_albedo)
    check((shaded==0)==MobileQuality.wanted(),"the shade is on only off a phone: %d surfaces" % shaded)
    VanVariants.decorate(game.body_art,game.garage.wheels,game.taxi.door_art,0)
    # A sample out of reach of the cabin lamp compiles another shader than the mesh by the van.
    var lamp: OmniLight3D = warmup.beside
    check(lamp!=null and lamp.visible and lamp.global_position.distance_to(game.car.global_position)<lamp.omni_range,
        "the samples are drawn by the van, under the cabin lamp")
    check(game.day_night.blend==0.0 and not game.day_night.enabled and game.winter.cover==0.0 and not game.winter.enabled,
        "the day and the summer are untouched")

    var unseen := _unseen(game)
    check(unseen.is_empty(),"the walk over the world passes over nothing: %s" % [unseen])
    _walk_sees_or_says()
    _every_flag_counts()
    await _stuck_warm_up_lets_go(game)

    var clods := ShaderWarmup.new()
    game.add_child(clods)
    var wet: Mesh = game.wet_fx.get_node("WetMudClods").multimesh.mesh
    clods.add(game.mud_fx.multimesh.mesh.surface_get_material(0),game.mud_fx.multimesh.mesh)
    clods.add(wet.surface_get_material(0),wet)
    check(clods.count==1,"wet and dry mud clods share one shader")
    clods.free()

    var second := ShaderWarmup.new()
    game.add_child(second)
    var material := StandardMaterial3D.new()
    second.add(material,BoxMesh.new())
    second.add(material,BoxMesh.new())
    second.add(StandardMaterial3D.new(),BoxMesh.new())
    check(second.count==1,"the same shader on the same kind of mesh is one sample: %d" % second.count)
    var before := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
    var finished := [0]
    second.finished.connect(func() -> void: finished[0] += 1)
    second.run(game.chase)
    check(finished[0]==1 and Performance.get_monitor(Performance.OBJECT_NODE_COUNT)==before,"run finishes and leaves the number of nodes as it was")
    var other := ShaderMaterial.new()
    other.shader = Shader.new()
    other.shader.code = "shader_type spatial;"
    second.add(other)
    second.run(game.chase)
    check(finished[0]==1,"a second run does nothing")
    var gone := [weakref(other),weakref(other.shader)]
    var third := ShaderWarmup.new()
    game.add_child(third)
    third.add(other,BoxMesh.new())
    check(third.has(other) and third.count==1,"a shader of its own is registered")
    third.run(game.chase)
    check(third.has(other) and third.count==1,"and still known after the run")
    second.free()
    other = null
    check(gone.all(func(it: WeakRef) -> bool: return it.get_ref()==null),"after the run nothing of the warm-up keeps a material or its shader")
    third.free()

    # As with a renderer, but the frames are the tree's: the warm-up pauses, then gives back what it found.
    for was_paused: bool in [false,true]:
        var drawn := ShaderWarmup.new()
        game.add_child(drawn)
        drawn.draws = true
        drawn.frame_drawn = process_frame
        drawn.add(material,BoxMesh.new())
        drawn.beside = lamp
        paused = was_paused
        drawn.run(game.chase)
        check(drawn.running and paused,"the tree is paused while the warm-up draws (before: %s)" % was_paused)
        var samples: Array = game.chase.get_children().filter(func(node: Node) -> bool:
            return node is GeometryInstance3D and node.material_override==material)
        check(samples.size()==2 and samples[0].global_position.distance_to(lamp.global_position)<0.5 and samples[1].global_position.distance_to(lamp.global_position)>lamp.omni_range+0.5,
            "the sample is drawn under the cabin lamp and out of its reach")
        if drawn.running:
            await drawn.finished
        check(paused==was_paused,"after the warm-up the pause is as it was: %s" % was_paused)
        paused = false
        drawn.queue_free() # still emitting finished here
    # A lamp with a shadow lights in a pass of its own: what only one of two such lamps reaches has another shader.
    for shadow: bool in [true,false]:
        var lit := ShaderWarmup.new()
        game.add_child(lit)
        lit.draws = true
        lit.frame_drawn = process_frame
        lit.beside = lamp
        lit.add(material,BoxMesh.new())
        for i in 2:
            var beam: SpotLight3D = game.lamps.beams[i].duplicate()
            beam.shadow_enabled = shadow and i==0
            lit.add_lamp(beam)
        var seen := {} # lamps that burn -> samples drawn with them
        lit.run(game.chase)
        while lit.running:
            var burning: Array = game.chase.get_children().filter(func(node: Node) -> bool: return node is SpotLight3D and node.visible)
            seen[burning.map(func(beam: SpotLight3D) -> bool: return beam.shadow_enabled)] = game.chase.get_children().filter(
                func(node: Node) -> bool: return node is GeometryInstance3D and node.material_override==material and node.visible).size()
            await process_frame
        check(seen==({[]:2,[true,false]:2,[true]:1,[false]:1} if shadow else {[]:2,[false,false]:2}),"the lamps burn together, and one with and one without a shadow alone for what is far from the van: %s" % seen)
        lit.queue_free()
        for beam: Node in lit._lamps:
            beam.queue_free()
    # In a browser each shader makes every visit longer: what is at the van is drawn once, and the lamp with a shadow does not burn alone.
    check(not warmup.brief,"an app draws each sample near and far")
    var short := ShaderWarmup.new()
    game.add_child(short)
    short.brief = true
    short.draws = true
    short.frame_drawn = process_frame
    short.beside = lamp
    short.add(material,BoxMesh.new())
    var far_thing := MeshInstance3D.new()
    far_thing.mesh = CapsuleMesh.new()
    far_thing.material_override = material
    short.add_kinds(far_thing)
    for i in 2:
        var beam: SpotLight3D = game.lamps.beams[i].duplicate()
        beam.shadow_enabled = i==0
        short.add_lamp(beam)
    var distances: Array = []
    var burnt: Array = []
    short.run(game.chase)
    while short.running:
        burnt.append(game.chase.get_children().filter(func(node: Node) -> bool: return node is SpotLight3D and node.visible).map(func(beam: SpotLight3D) -> bool: return beam.shadow_enabled))
        if burnt.size()==1:
            distances = game.chase.get_children().filter(func(node: Node) -> bool: return node is GeometryInstance3D and node.material_override==material).map(
                func(node: Node3D) -> bool: return node.global_position.distance_to(lamp.global_position)<lamp.omni_range)
        await process_frame
    check(distances==[true,true,false],"a browser draws what is at the van in the light of the cabin lamp only, the rest out of it too: %s" % [distances])
    check(burnt==[[],[true,false],[false]],"by day, with both headlamps and with the one without a shadow: %s" % [burnt])
    short.queue_free()
    far_thing.free()
    for beam: Node in short._lamps:
        beam.queue_free()
    # Of the things at the van the cabin lamp of a phone leaves out those of the course: in its light they would have a shader that
    # is never used there, and the one that is would be missing.
    var ground: MeshInstance3D = game.winter.layers[0]
    check(warmup.lights(game.body_art.find_children("*","MeshInstance3D",true,false)[0]) and warmup.lights(ground)==not MobileQuality.wanted(),
        "the cabin lamp lights the van, and the ground only off a phone")
    var sides := ShaderWarmup.new()
    game.add_child(sides)
    sides.brief = true
    sides.draws = true
    sides.frame_drawn = process_frame
    sides.beside = lamp
    sides.add(material,BoxMesh.new())
    sides.add(material,BoxMesh.new(),false)
    var course_label := Label3D.new()
    course_label.layers = MobileQuality.OUTDOORS
    sides.add_kinds(course_label)
    sides.run(game.chase)
    var near: Array = game.chase.get_children().filter(func(node: Node) -> bool: return node is GeometryInstance3D and node.material_override==material).map(
        func(node: Node3D) -> bool: return node.global_position.distance_to(lamp.global_position)<lamp.omni_range)
    check(near==[true,false],"a browser draws a thing at the van where it will be, in the light of that lamp or out of it: %s" % [near])
    var labels: Array = game.chase.get_children().filter(func(node: Node) -> bool: return node is Label3D)
    check(labels.size()==2 and labels.all(func(label: Label3D) -> bool: return label.layers&lamp.light_cull_mask!=0),
        "the sample of a label from the course is one that the lamp reaches, as other labels are: %d" % labels.size())
    if sides.running:
        await sides.finished
    sides.queue_free()
    course_label.free()
    # Where the list of a page does not help, each shader would be built under the cover, for seconds: then the warm-up draws nothing.
    for answer: bool in [true,false]:
        var asked := ShaderWarmup.new()
        game.add_child(asked)
        asked.brief = true
        asked.draws = true
        asked.frame_drawn = process_frame
        asked.beside = lamp
        asked.add(material,BoxMesh.new())
        asked.helped = func() -> bool:
            await process_frame
            return answer
        var shown := 0
        var panels := []
        for i in 2:
            asked.panels.append(func() -> void: panels.append([i,Engine.get_process_frames(),paused and asked.get_child_count()==1]))
        asked.run(game.chase)
        check(asked.running and paused and asked.get_child_count()==1,"the cover is there while the page is asked")
        while asked.running:
            shown = maxi(shown,game.chase.get_children().filter(func(node: Node) -> bool: return node is GeometryInstance3D and node.material_override==material).size())
            await process_frame
        check(shown==int(answer) and not paused and asked.done and asked.get_child_count()==0,"the list helps: %s, samples drawn: %d" % [answer,shown])
        check(panels.is_empty() if not answer else panels.size()==2 and panels[0][0]==0 and panels[1][0]==1 and panels[1][1]>panels[0][1] and panels[0][2] and panels[1][2],
            "and the panels open under the cover, one in a frame: %s" % [panels])
        asked.queue_free()
    await process_frame
    quit(int(failures!=0))
