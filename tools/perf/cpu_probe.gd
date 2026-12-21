extends SceneTree
## Headless CPU cost of simulation (physics + scripts, no rendering) while driving.
func _initialize() -> void:
    call_deferred("_run")
func _run() -> void:
    var tps := int(OS.get_environment("TPS")) if OS.get_environment("TPS") != "" else 120
    Engine.physics_ticks_per_second = tps
    var lab = load("res://lab.tscn").instantiate()
    root.add_child(lab)
    current_scene = lab
    for i in 60:
        await physics_frame
    Input.action_press("Throttle")
    Input.action_press("Steer Left")
    var ticks := tps * 10
    var t0 := Time.get_ticks_usec()
    for i in ticks:
        await physics_frame
    var us := Time.get_ticks_usec() - t0
    print("CPU tps=%d ticks=%d total=%.0fms per_tick=%.3fms per_second_of_game=%.0fms speed=%.1f" % [tps, ticks, us/1000.0, us/1000.0/ticks, us/1000.0/10.0, lab.car.linear_velocity.length()*3.6])
    quit(0)
