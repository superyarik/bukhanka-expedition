extends SceneTree
var lab: Node3D
func _initialize() -> void:
    call_deferred("_run")
func frames(n: int) -> void:
    for i in n:
        await process_frame
func ground_y(x: float, z: float) -> float:
    var q := PhysicsRayQueryParameters3D.create(Vector3(x, 300, z), Vector3(x, -100, z))
    q.exclude = [lab.car.get_rid()]
    var hit := lab.get_world_3d().direct_space_state.intersect_ray(q)
    return hit.position.y if hit else 0.0
func _run() -> void:
    DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
    RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
    var tag := "PHONE" if "--mobile-quality" in OS.get_cmdline_user_args() else "DESKTOP"
    lab = load("res://lab.tscn").instantiate()
    root.add_child(lab)
    current_scene = lab
    await frames(5)
    var spawn: Transform3D = lab.car.global_transform
    var spots := [["Старт", spawn.origin.x, spawn.origin.z, spawn.basis.get_euler().y], ["Станция Тихая", 245.0, 600.0, PI], ["Грязь и мойка", 240.0, -175.0, PI], ["Горный ангар", 478.0, 320.0, PI], ["Картонный городок", 218.0, -20.0, PI], ["Полигон прицепов", 240.0, 350.0, PI]]
    for s in spots:
        lab._teleport(Vector3(s[1], ground_y(s[1], s[2]) + 1.2, s[2]), s[3])
        await frames(45)
        var dc := 0.0; var tris := 0.0; var rcpu := 0.0
        for i in 60:
            await process_frame
            dc += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
            tris += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
            rcpu += RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
        print("CMP %s|%s|%.0f|%.0f|%.2f" % [tag, s[0], dc/60, tris/60000, rcpu/60])
    lab.flight.start()
    Input.action_press("flight_up")
    await frames(600)
    Input.action_release("flight_up")
    var dc2 := 0.0
    for i in 60:
        await process_frame
        dc2 += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
    print("CMP %s|Полёт|%.0f|0|0" % [tag, dc2/60])
    root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir().path_join("flight_%s.png") % tag)
    lab.flight.stop()
    lab._teleport(spawn.origin, spawn.basis.get_euler().y)
    await frames(60)
    root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir().path_join("spawn_%s.png") % tag)
    quit(0)
