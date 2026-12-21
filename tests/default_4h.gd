extends SceneTree

var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    if not ok:
        failures += 1

func is_4h(game: Node3D) -> bool:
    var car: Vehicle = game.car
    return game.mode == 1 and car.drive_wheels.size() == 4 and car.front_axle.is_drive_axle and car.rear_axle.is_drive_axle and is_equal_approx(car.front_torque_split,.5) and not car.front_axle.differential_locked and not car.rear_axle.differential_locked

func _run() -> void:
    var game: Node3D = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    await physics_frame
    check(game.free_mode and is_4h(game), "fresh free roam starts with all four wheels driven in 4H")
    game.set_mode(0,false)
    game.reset_vehicle()
    check(game.mode == 0 and game.car.drive_wheels.size() == 2, "recovering vehicle preserves manually selected 2H")
    game._new_run()
    check(not game.free_mode and is_4h(game), "new time trial starts in 4H")
    game.set_mode(3,false)
    game._open_world()
    check(game.free_mode and is_4h(game), "returning to free roam starts in 4H and unlocks both axles")
    quit(1 if failures else 0)
