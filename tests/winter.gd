extends SceneTree
## Winter in the game. The ground shows the snow in its own material, and with
## -- --gfx-disable=ground in the winter material laid over it: run both ways.
const GraphicsProfile = preload("res://graphics_profile.gd")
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
    var new_ground := not GraphicsProfile.disabled("ground")
    var seen: Material = road_surf.get_active_material(0) if is_instance_valid(road_surf) else null
    if new_ground:
        check(winter.cover > start_cover and winter.layers.size() > 25 and road_surf in winter.layers and winter.layers.all(func(mesh: MeshInstance3D) -> bool: return mesh.material_override == null and game.ground_visuals.owns(mesh.get_active_material(0))), "snow accumulates progressively on original roads and open world ground, in their own material")
    else:
        check(winter.cover > start_cover and winter.ground_material_override_count() > 25 and seen == winter.snow_mat, "snow accumulates progressively on original roads and open world ground")
    var amount: Variant = (seen as ShaderMaterial).get_shader_parameter("snow_cover") if seen is ShaderMaterial else null
    check(amount != null and is_equal_approx(amount,winter.cover), "accumulation depth is passed to the actual visual material")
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
    if new_ground:
        check(road_surf.get_active_material(0) == seen and (seen as ShaderMaterial).get_shader_parameter("snow_cover") == 0.0, "the ground is bare again in the same material")
    quit(int(misses != 0))
