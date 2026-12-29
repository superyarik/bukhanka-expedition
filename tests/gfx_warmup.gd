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
    # Ford spray and tyre smoke: on the M12 drawing them at the start cost more of a first start than
    # the freezes it removed, so they are left to their first visit.
    for part: String in ["WaterDrops","FoamRipples"]:
        var spray: Mesh = game.wet_fx.get_node(part).multimesh.mesh
        check(not warmup.has(spray.surface_get_material(0)),"ford spray is left to the first ford: "+part)
    check(not warmup.has(game.drift_smoke.puffs[0].mesh.surface_get_material(0)),"tyre smoke is left to the first drift")
    check(warmup.has(game.mud_fx.multimesh.mesh.surface_get_material(0)),"mud clods are registered")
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
    second.run(game.chase)
    check(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)==before,"run leaves the number of nodes as it was")
    var other := ShaderMaterial.new()
    other.shader = Shader.new()
    other.shader.code = "shader_type spatial;"
    second.add(other)
    second.run(game.chase)
    check(second.count==2 and Performance.get_monitor(Performance.OBJECT_NODE_COUNT)==before and not paused,"a second run does nothing")
    quit(int(failures!=0))
