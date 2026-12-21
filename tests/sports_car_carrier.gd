extends SceneTree

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var layout = load("res://trailer_layout.gd")
    var rig: Node3D = load("res://trailer_rig.gd").new()
    root.add_child(rig)
    rig.set_physics_process(false)
    for i: int in layout.PARKS.size():
        rig._spawn(i,Vector3(i * 14,0.58,0))
    if rig.trailers.size() != 4:
        print("FAIL expected the fourth trailer at the yard")
        rig.free()
        quit(1)
        return
    var carrier: RigidBody3D = rig.trailers[3]
    var payload := carrier.get_node_or_null("SportsCar")
    var ok: bool = payload != null and rig.title(carrier) == "Спорткар" and rig.tyre_hubs[carrier].size() == 4
    if ok:
        var mesh: MeshInstance3D = payload.find_child("SportsCarExterior",true,false) as MeshInstance3D
        ok = mesh != null and mesh.mesh != null and mesh.mesh.get_surface_count() >= 5
        if ok:
            var bounds: AABB = (payload as Node3D).global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
            var triangles := 0
            var has_red_paint := false
            for i: int in mesh.mesh.get_surface_count():
                triangles += mesh.mesh.surface_get_array_index_len(i) / 3
                var mat := mesh.mesh.surface_get_material(i) as StandardMaterial3D
                if mat != null and mat.albedo_color.r > 0.65 and mat.albedo_color.g < 0.15 and mesh.mesh.surface_get_array_index_len(i) > 600:
                    has_red_paint = true
            ok = has_red_paint and triangles > 35000 and triangles < 190000 and absf(bounds.position.y - .0685) < .02 and bounds.position.z > -2.76 and bounds.end.z < 2.15
    if ok:
        var mirrors := payload.find_child("SportsCarMirrors",true,false) as MeshInstance3D
        ok = mirrors != null and mirrors.mesh != null and mirrors.mesh.get_surface_count() >= 3
        if ok:
            var size := mirrors.get_aabb().size
            ok = size.x > 1.8 and size.x < 2.45 and size.y > .18 and size.y < .31 and size.z < .38
    if ok and OS.get_cmdline_user_args().size() == 1:
        var scene := GLTFDocument.new()
        var state := GLTFState.new()
        if scene.append_from_scene(carrier, state) == OK:
            scene.write_to_filesystem(state, OS.get_cmdline_user_args()[0])
    print(("PASS " if ok else "FAIL ") + "detailed red sports car and separate mirror batch fit the tandem deck")
    rig.free()
    quit(0 if ok else 1)
