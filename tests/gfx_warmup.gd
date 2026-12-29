extends SceneTree
## Shader warm-up: every material that the game may draw first later is registered, and the warm-up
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
    check(warmup.count>10,"the game warms its materials at the start: %d samples" % warmup.count)
    check(warmup.done==MobileQuality.wanted(),"only a phone profile draws the warm-up: a PC start is not delayed")
    check(not paused and warmup.get_child_count()==0,"the warm-up is over: the tree runs, no samples or cover left")
    check(warmup.has(game.winter.snow.mesh.material),"snow flakes are registered")
    check(warmup.has(game.winter.snow_mat),"winter ground is registered")
    check(warmup.has(game.winter.tracks.mat) and warmup.has(game.grass_tracks.mat),"snow ruts and grass tracks are registered")
    for batch: MultiMeshInstance3D in game.wet_fx.find_children("*","MultiMeshInstance3D",true,false):
        check(warmup.has(batch.multimesh.mesh.surface_get_material(0)),"wet spray is registered: "+batch.name)
    check(warmup.has(game.drift_smoke.puffs[0].mesh.surface_get_material(0)),"tyre smoke is registered")
    check(warmup.has(game.mud_fx.multimesh.mesh.surface_get_material(0)),"mud clods are registered")
    check(game.day_night.blend==0.0 and not game.day_night.enabled and game.winter.cover==0.0 and not game.winter.enabled,
        "the day and the summer are untouched")

    var second := ShaderWarmup.new()
    game.add_child(second)
    var far := MeshInstance3D.new()
    far.mesh = BoxMesh.new()
    far.material_override = ShaderMaterial.new()
    far.material_override.shader = Shader.new()
    far.material_override.shader.code = "shader_type spatial; render_mode unshaded;"
    game.add_child(far)
    far.position = Vector3(0,0,400)
    second.add_tree(far,Vector3.ZERO,150.0)
    check(second.count==0,"a shader seen only far from the start waits for its first visit")
    second.add_tree(far,Vector3(0,0,300),150.0)
    check(second.count==1 and second.has(far.material_override),"the same node is registered when the start is near it")
    far.free()
    var material := StandardMaterial3D.new()
    second.add(material,BoxMesh.new())
    second.add(material,BoxMesh.new())
    second.add(StandardMaterial3D.new(),BoxMesh.new())
    check(second.count==2,"the same shader on the same kind of mesh is one sample: %d" % second.count)
    var sun: DirectionalLight3D = game.find_children("*","DirectionalLight3D",true,false)[0]
    var layers := [sun.layers,game.chase.cull_mask]
    var before := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
    second.run(game.chase)
    check(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)==before,"run leaves the number of nodes as it was")
    var other := ShaderMaterial.new()
    other.shader = Shader.new()
    other.shader.code = "shader_type spatial;"
    second.add(other)
    check([sun.layers,game.chase.cull_mask]==layers,"the sun and the camera get their layers back")
    second.run(game.chase)
    check(second.count==3 and Performance.get_monitor(Performance.OBJECT_NODE_COUNT)==before and not paused,"a second run does nothing")
    quit(int(failures!=0))
