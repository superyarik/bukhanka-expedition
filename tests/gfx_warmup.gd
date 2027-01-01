extends SceneTree
## Shader warm-up: the materials of the effects that show up later are registered, and the warm-up
## leaves no trace. Headless has no renderer: the run must end here without waiting for frames.
const ShaderWarmup = preload("res://shader_warmup.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const VanVariants = preload("res://van_variants.gd")
const GraphicsProfile = preload("res://graphics_profile.gd")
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

func _run() -> void:
    var game: Node3D = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    await ticks(20)
    var warmup: Node = game.warmup
    check(warmup.count>=4,"the game warms its materials at the start: %d samples" % warmup.count)
    check(warmup.done==MobileQuality.wanted(),"only a phone profile draws the warm-up: a PC start is not delayed")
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
    check(shaded==0 or not MobileQuality.wanted(),"no baked shade on a phone: %d surfaces; tests/gfx_van_shade.gd asks for it off one" % shaded)
    VanVariants.decorate(game.body_art,game.garage.wheels,game.taxi.door_art,0)
    # A sample out of reach of the cabin lamp compiles another shader than the mesh by the van.
    var lamp: OmniLight3D = warmup.beside
    check(lamp!=null and lamp.visible and lamp.global_position.distance_to(game.car.global_position)<lamp.omni_range,
        "the samples are drawn by the van, under the cabin lamp")
    check(game.day_night.blend==0.0 and not game.day_night.enabled and game.winter.cover==0.0 and not game.winter.enabled,
        "the day and the summer are untouched")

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
        check(samples.size()==1 and samples[0].global_position.distance_to(lamp.global_position)<0.5,
            "the sample itself is drawn at the node it was given, not in front of the camera")
        if drawn.running:
            await drawn.finished
        check(paused==was_paused,"after the warm-up the pause is as it was: %s" % was_paused)
        paused = false
        drawn.queue_free() # still emitting finished here
    quit(int(failures!=0))
