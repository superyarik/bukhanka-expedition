extends SceneTree

var fails := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, label: String) -> void:
    print(("PASS " if yes else "FAIL ") + label)
    fails += int(not yes)

func ticks(n: int) -> void:
    for frame in n:
        await physics_frame

func push(action: String) -> void:
    Input.action_press(action)
    await ticks(2)
    Input.action_release(action)
    await ticks(2)

func dark(sources: Array) -> bool:
    return sources.all(func(s: SpotLight3D) -> bool: return not s.visible and is_zero_approx(s.light_energy))

func _probe() -> void:
    var game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    # Fly from the road start: the ground there is level enough to land after the short flight.
    game.reset_vehicle()
    var flight = game.flight
    var sources: Array[Node] = flight.fx.find_children("EngineSpill*", "SpotLight3D", true, false)
    check(sources.size() == 4, "four actual SpotLight3D sources mounted at the hover pods")
    if sources.size() != 4:
        quit(1)
        return
    var pods := {}
    for spot in sources:
        var anchor: Node3D = spot.get_parent().get_parent() # nozzle, then the folded wheel's pod
        var center := anchor.position
        var axis: Vector3 = -spot.transform.basis.z
        check(anchor.get_parent() == flight.fx and absf(absf(center.x) - 0.80) < 0.02 and absf(absf(center.z) - 1.15) < 0.02
            and spot.position.y < -0.10 and spot.position.y > -0.25
            and axis.dot(Vector3.DOWN) > 0.99 and spot.light_color.b > spot.light_color.g and spot.light_color.g > spot.light_color.r
            and not spot.shadow_enabled and spot.spot_range < 8.0, "source under its nozzle with short blue downward cone")
        pods[Vector2(center.x, center.z)] = true
    check(pods.size() == 4, "one source per distinct engine, no duplicate lights")
    await ticks(70)
    check(dark(sources), "parked daylight emits no spill")
    await push("toggle_night")
    Input.action_press("Brakes")
    await ticks(144)
    var lamps = game.car.get_node("VehicleLamps")
    var stop_energy: float = lamps.tail_pool.light_energy
    Input.action_release("Brakes")
    check(game.day_night.blend > 0.98 and dark(sources), "parked night emits no engine spill")
    await push("toggle_flight")
    check(flight.active and flight.gear_tuck < 0.2 and dark(sources), "initial lift before deployment adds no engine spill")
    var partial := false
    for frame in 420:
        await physics_frame
        var spot := sources[0] as SpotLight3D
        partial = partial or (flight.gear_tuck > 0.8 and flight.gear_tuck < 0.98 and spot.visible and spot.light_energy > 0.03 and spot.light_energy < 0.38)
        if flight.gear_tuck > 0.95:
            break
    await ticks(8)
    check(partial, "spill fades in during real gear-tuck animation")
    var energy := 0.0
    var visible := true
    for source: SpotLight3D in sources:
        energy += source.light_energy
        visible = visible and source.is_visible_in_tree()
    check(visible and flight.altitude() > 2.0 and flight.altitude() < (sources[0] as SpotLight3D).spot_range
        and energy >= stop_energy * 0.65 and energy <= stop_energy * 1.15,
        "all four nozzles light low hover footprint with rear stop-light energy budget")
    Input.action_press("Throttle")
    Input.action_press("Steer Left")
    await ticks(65)
    Input.action_release("Throttle")
    Input.action_release("Steer Left")
    check(sources.all(func(s: SpotLight3D) -> bool: return (-s.global_basis.z).dot(-flight.fx.global_basis.y) > 0.998),
        "banking rotates light directions with all four engines")
    await push("toggle_night")
    await ticks(145)
    check(flight.active and flight.gear_tuck > 0.95 and dark(sources), "switching to day extinguishes spill while engines remain deployed")
    await push("toggle_night")
    await ticks(145)
    check(flight.active and (sources[0] as SpotLight3D).visible, "return to night while flying restores spill")
    await push("toggle_flight")
    var faded_on_approach := false
    for frame in 900:
        await physics_frame
        if flight.active and flight.gear_tuck < 0.21:
            faded_on_approach = faded_on_approach or dark(sources)
        if not flight.active:
            break
    await ticks(5)
    check(not flight.active and faded_on_approach and dark(sources), "landing folds away spill before touchdown and clears it on parking")
    quit(int(fails != 0))
