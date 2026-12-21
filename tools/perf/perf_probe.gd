extends SceneTree
## Rendering/CPU probe for Bukhanka. Run windowed (not headless) so the renderer is real.
## Prints one CSV-ish line per scenario plus scene node counts.

var lab: Node3D
var vp_rid: RID
var out_dir := OS.get_user_data_dir()

func _initialize() -> void:
    call_deferred("_run")

func frames(n: int) -> void:
    for i in n:
        await process_frame

func count_nodes(node: Node, acc: Dictionary) -> void:
    var cls := node.get_class()
    acc[cls] = int(acc.get(cls, 0)) + 1
    if node is Light3D and (node as Light3D).shadow_enabled:
        acc["*shadow_lights"] = int(acc.get("*shadow_lights", 0)) + 1
    if node is GeometryInstance3D and (node as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
        acc["*shadow_casters"] = int(acc.get("*shadow_casters", 0)) + 1
    if node is GeometryInstance3D and (node as GeometryInstance3D).visibility_range_end > 0.0:
        acc["*with_visibility_range"] = int(acc.get("*with_visibility_range", 0)) + 1
    if node is CPUParticles3D:
        acc["*cpu_particle_amount"] = int(acc.get("*cpu_particle_amount", 0)) + (node as CPUParticles3D).amount
    for child in node.get_children():
        count_nodes(child, acc)

func ground_y(x: float, z: float) -> float:
    var space := lab.get_world_3d().direct_space_state
    var q := PhysicsRayQueryParameters3D.create(Vector3(x, 300, z), Vector3(x, -100, z))
    q.exclude = [lab.car.get_rid()]
    var hit := space.intersect_ray(q)
    return hit.position.y if hit else 0.0

func measure(label: String, settle := 40, n := 90) -> Dictionary:
    await frames(settle)
    var dc := 0.0; var obj := 0.0; var prim := 0.0; var proc := 0.0; var phys := 0.0; var gpu := 0.0; var cpu_render := 0.0
    var worst := 0.0
    var last := Time.get_ticks_usec()
    var start := last
    for i in n:
        await process_frame
        var now := Time.get_ticks_usec()
        worst = maxf(worst, (now - last) / 1000.0)
        last = now
        dc += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
        obj += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
        prim += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
        proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
        phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
        gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
        cpu_render += RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)
    var avg_ms := (Time.get_ticks_usec() - start) / 1000.0 / n
    var r := {"label": label, "draw_calls": dc / n, "objects": obj / n, "primitives_k": prim / n / 1000.0,
        "frame_ms": avg_ms, "worst_ms": worst, "process_ms": proc / n, "physics_ms": phys / n,
        "gpu_ms": gpu / n, "render_cpu_ms": cpu_render / n}
    print("PERF %-34s dc=%6.0f obj=%5.0f tris=%6.0fk frame=%5.2fms worst=%6.1fms proc=%5.2f phys=%5.2f gpu=%5.2f rcpu=%5.2f" % [
        label, r.draw_calls, r.objects, r.primitives_k, r.frame_ms, r.worst_ms, r.process_ms, r.physics_ms, r.gpu_ms, r.render_cpu_ms])
    return r

func go_to(x: float, z: float, yaw: float) -> void:
    lab._teleport(Vector3(x, ground_y(x, z) + 1.2, z), yaw)
    await frames(5)

func edge_energy(img: Image) -> float:
    # Mean absolute luminance gradient over the upper 3D area (HUD-free band).
    var w := img.get_width(); var h := img.get_height()
    var total := 0.0; var count := 0
    for y in range(int(h * 0.25), int(h * 0.55), 2):
        for x in range(int(w * 0.1), int(w * 0.9) - 1, 2):
            total += absf(img.get_pixel(x, y).get_luminance() - img.get_pixel(x + 1, y).get_luminance())
            count += 1
    return total / maxf(count, 1)

func shot(name: String) -> float:
    await frames(3)
    var img := root.get_viewport().get_texture().get_image()
    img.save_png(out_dir.path_join(name + ".png"))
    return edge_energy(img)

func _run() -> void:
    DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
    Engine.max_fps = 0
    vp_rid = root.get_viewport_rid()
    RenderingServer.viewport_set_measure_render_time(vp_rid, true)
    print("INFO renderer=", RenderingServer.get_current_rendering_method(), " driver=", RenderingServer.get_current_rendering_driver_name(),
        " adapter=", RenderingServer.get_video_adapter_name(), " window=", DisplayServer.window_get_size())

    var t0 := Time.get_ticks_msec()
    lab = load("res://lab.tscn").instantiate()
    root.add_child(lab)
    current_scene = lab
    var t_ready := Time.get_ticks_msec() - t0
    await process_frame
    await process_frame
    print("INFO build_world_ms=", t_ready, " first_frames_ms=", Time.get_ticks_msec() - t0)

    var spawn: Transform3D = lab.car.global_transform
    var acc := {}
    count_nodes(lab, acc)
    var keys := acc.keys()
    keys.sort_custom(func(a, b): return acc[a] > acc[b])
    var line := "NODES total=%d" % lab.get_tree().get_node_count()
    for k in keys.slice(0, 26):
        line += " %s=%d" % [k, acc[k]]
    print(line)

    var sun: DirectionalLight3D = lab.find_children("*", "DirectionalLight3D", true, false)[0]
    print("INFO sun shadow mode=", sun.directional_shadow_mode, " max_distance=", sun.directional_shadow_max_distance,
        " camera_far=", lab.chase.far, " physics_tps=", Engine.physics_ticks_per_second)

    # Spawn baseline + rendering toggles.
    await measure("spawn")
    sun.shadow_enabled = false
    await measure("spawn, sun shadow OFF")
    sun.shadow_enabled = true
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
    sun.directional_shadow_max_distance = 30.0
    await measure("spawn, shadow ORTHO 30m")
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
    sun.directional_shadow_max_distance = 55.0

    # 3D resolution scaling: does Compatibility honour it?
    var e_full := await shot("scale_100")
    await measure("spawn, scaling_3d 1.0 (ref)", 10, 60)
    root.get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
    root.get_viewport().scaling_3d_scale = 0.5
    var e_half := await shot("scale_050")
    await measure("spawn, scaling_3d 0.5", 10, 60)
    root.get_viewport().scaling_3d_scale = 1.0
    print("INFO scaling_3d edge energy full=%.5f half=%.5f ratio=%.2f" % [e_full, e_half, e_half / maxf(e_full, 1e-6)])

    # Physics rate.
    Engine.physics_ticks_per_second = 60
    await measure("spawn, physics 60 Hz")
    Engine.physics_ticks_per_second = 120

    # Locations.
    var spots := [
        ["Посёлок Северный", -375.0, -91.0], ["Гараж Северный", -369.0, -100.0], ["Картонный городок", 218.0, -20.0],
        ["Грязь и мойка", 240.0, -175.0], ["Полигон прицепов", 240.0, 350.0], ["Горный ангар", 478.0, 320.0],
        ["Станция Тихая", 245.0, 600.0], ["Каменный брод", 468.0, 40.0]]
    for s in spots:
        await go_to(s[1], s[2], PI)
        await measure("at " + s[0])
        await shot("at_" + str(s[1]) + "_" + str(s[2]))

    # Cardboard town: shadow off to isolate shadow pass cost on many nodes.
    await go_to(218.0, -20.0, PI)
    sun.shadow_enabled = false
    await measure("at Картонный городок, shadow OFF")
    sun.shadow_enabled = true

    # First-time feature toggles at spawn: hitch (worst frame) and steady cost.
    lab._teleport(spawn.origin, spawn.basis.get_euler().y)
    await frames(5)
    var ft0 := Time.get_ticks_usec()
    lab.day_night.toggle()
    await process_frame
    print("INFO first night toggle frame_ms=%.1f" % ((Time.get_ticks_usec() - ft0) / 1000.0))
    await measure("spawn, NIGHT", 120, 90)
    lab.day_night.toggle()
    await frames(200)
    ft0 = Time.get_ticks_usec()
    lab.winter.toggle()
    await process_frame
    print("INFO first winter toggle frame_ms=%.1f" % ((Time.get_ticks_usec() - ft0) / 1000.0))
    await measure("spawn, WINTER (after 5 s)", 600, 90)
    lab.winter.toggle()
    await frames(300)

    # Flight high above the map.
    lab.flight.start()
    Input.action_press("flight_up")
    await frames(600)
    Input.action_release("flight_up")
    print("INFO flight altitude y=%.1f camera_far=%.0f" % [lab.car.global_position.y, lab.chase.far])
    await measure("flight, high")
    await shot("flight_high")
    print("PERF_DONE")
    quit(0)
