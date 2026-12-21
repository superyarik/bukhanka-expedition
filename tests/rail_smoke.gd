extends SceneTree
## Station «Тихая»: the locomotive chimney always smokes. Until 0.26.0 this came from OTA data.

var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, label: String) -> void:
    print(("PASS " if yes else "FAIL ")+label)
    failures += int(not yes)

func _probe() -> void:
    var scene := load("res://lab.tscn") as PackedScene
    if scene == null:
        check(false, "load main game scene")
        quit(1)
        return
    var game := scene.instantiate() as Node3D
    root.add_child(game)
    current_scene = game
    await process_frame
    check(root.get_node_or_null("OtaLoader") == null,"no OTA loader: the game makes no network requests")
    var nozzle := game.find_child("RailChimneyNozzle",true,false) as Marker3D
    check(nozzle != null,"train has an aligned chimney nozzle")
    var smoke := game.find_child("RailChimneySmoke",true,false) as CPUParticles3D
    check(smoke != null,"station smoke is always on")
    if smoke != null:
        check(smoke.emitting and smoke.amount>=70 and smoke.lifetime>=5.0 and smoke.preprocess>=3.0 and smoke.one_shot==false,"continuous, dense plume is visible soon after loading")
        check(smoke.gravity.y>0.0 and smoke.direction.y>0.85 and smoke.color_ramp!=null and smoke.scale_amount_curve!=null,"smoke rises, expands and fades")
        check(smoke.mesh is QuadMesh and smoke.mesh.material is StandardMaterial3D and smoke.mesh.material.albedo_texture!=null,"uses softly textured camera-facing sprites")
        check(nozzle != null and smoke.global_position.is_equal_approx(nozzle.global_position),"smoke starts exactly at chimney outlet")
        var local_floor: float = game.course.sample(smoke.global_position.x,smoke.global_position.z)
        check(absf(smoke.global_position.z-637.0)<1.9 and smoke.global_position.x>=165.0 and smoke.global_position.x<=325.0 and smoke.global_position.y-local_floor>2.0,"emitter is above a train on the station tracks")
        check(smoke.find_children("*","CollisionObject3D",true,false).is_empty(),"no collision added to station approaches")
    quit(int(failures != 0))
