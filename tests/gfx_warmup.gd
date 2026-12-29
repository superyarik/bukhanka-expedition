extends SceneTree
## Shader warm-up: the materials of the effects that show up later are registered, and the warm-up
## leaves no trace. Headless has no renderer: the run must end here without waiting for frames.
const ShaderWarmup = preload("res://shader_warmup.gd")
const MobileQuality = preload("res://mobile_quality.gd")
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func _run() -> void:
    var game: Node3D = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    await ticks(20)
    var warmup: Node = game.warmup
    check(warmup.count>=4,"the game warms its materials at the start: %d samples" % warmup.count)
    check(warmup.done==MobileQuality.wanted(),"only a phone profile draws the warm-up: a PC start is not delayed")
    check(not paused and warmup.get_child_count()==0,"the warm-up is over: the tree runs, no samples or cover left")
    check(warmup.has(game.winter.snow.mesh.material),"snow flakes are registered")
    check(warmup.has(game.winter.snow_mat),"winter ground is registered")
    check(warmup.has(game.winter.tracks.mat) and warmup.has(game.grass_tracks.mat),"snow ruts and grass tracks are registered")
    for part: String in ["WaterDrops","FoamRipples"]:
        var spray: Mesh = game.wet_fx.get_node(part).multimesh.mesh
        check(warmup.has(spray.surface_get_material(0)),"ford spray is registered: "+part)
    check(warmup.has(game.drift_smoke.puffs[0].mesh.surface_get_material(0)),"tyre smoke is registered")
    check(warmup.has(game.grime.coat),"the mud on the van is registered")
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
