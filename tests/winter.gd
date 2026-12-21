extends SceneTree
var game: Node3D
var misses := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, message: String) -> void:
    print(("PASS " if yes else "FAIL ") + message)
    misses += int(not yes)

func wait_steps(n: int) -> void:
    for frame in n:
        await physics_frame

func press_j() -> void:
    var key := InputEventKey.new()
    key.physical_keycode = KEY_J
    key.pressed = true
    Input.parse_input_event(key)
    await wait_steps(8)
    key = InputEventKey.new()
    key.physical_keycode = KEY_J
    Input.parse_input_event(key)
    await wait_steps(2)

func _probe() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    if game.touch_ui:
        check(is_instance_valid(game.winter_button_label), "touch HUD has dedicated winter button")
    var winter := game.get_node_or_null("WinterWeather")
    if winter == null:
        check(false, "winter is installed in main game")
        quit(1)
        return
    check(not winter.enabled and winter.cover == 0.0, "starts in summer")
    await press_j()
    check(winter.enabled and winter.snow.emitting and winter.wiper_rigs.size() == 2, "J starts blizzard and two wipers")
    var start_angle: float = winter.wiper_rigs[0].rotation.z
    var start_cover: float = winter.cover
    await wait_steps(90)
    check(absf(winter.wiper_rigs[0].rotation.z-start_angle)>0.12, "windshield blades are mechanically animated")
    var road_surf: MeshInstance3D
    for part in game.course.get_children():
        if part is StaticBody3D and part.is_in_group("Road") and part.has_meta("winter_ground"):
            road_surf = part.get_child(0) as MeshInstance3D
            break
    check(winter.cover > start_cover and winter.ground_material_override_count() > 25 and is_instance_valid(road_surf) and road_surf.material_override == winter.snow_mat, "snow accumulates progressively on original roads and open world ground")
    check(is_equal_approx(float(winter.snow_mat.get_shader_parameter("snow_cover")),winter.cover), "accumulation depth is passed to the actual visual material")
    var original_z: float = game.car.global_position.z
    Input.action_press("Throttle")
    await wait_steps(1000)
    Input.action_release("Throttle")
    check(absf(game.car.global_position.z-original_z) > 5.0 and winter.tracks.mesh_triangles() > 0, "real driving generates visible ruts at wheel contacts")
    var before_air: int = winter.tracks.segment_count
    Input.action_press("toggle_flight")
    await wait_steps(2)
    Input.action_release("toggle_flight")
    await wait_steps(190)
    check(game.flight.active and winter.tracks.segment_count == before_air, "flight does not leave snow tracks")
    await press_j()
    await wait_steps(220)
    check(not winter.enabled and not winter.snow.emitting and winter.parked(), "J stops blizzard and parks blades")
    check(winter.cover == 0.0 and winter.tracks.segment_count == 0 and winter.ground_material_override_count() == 0, "summer restores original roads without winter ruts")
    quit(int(misses != 0))
