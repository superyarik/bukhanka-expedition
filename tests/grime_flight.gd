extends SceneTree
## Mud on the body must turn with the body skin when the flying van banks and pitches.
var game: Node3D
var fails := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, msg: String) -> void:
    print(("PASS " if yes else "FAIL ")+msg)
    fails += int(not yes)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

## Where the skin sits in the frame the mud pattern is drawn in.
func skin_in_mud_frame(skin: Node3D) -> Transform3D:
    game.grime.sync()
    var van_from_world: Transform3D = game.grime.coat.get_shader_parameter("van_from_world")
    return van_from_world*skin.get_global_transform_interpolated()

func moved(a: Transform3D, b: Transform3D) -> float:
    return maxf(a.basis.x.distance_to(b.basis.x)+a.basis.y.distance_to(b.basis.y),a.origin.distance_to(b.origin))

func fly_and_compare(label: String) -> void:
    var skin: Node3D = game.flight.art
    game.grime.set_grime(0.8)
    await ticks(60)
    var parked := skin_in_mud_frame(skin)
    var van_from_world: Transform3D = game.grime.coat.get_shader_parameter("van_from_world")
    check(moved(van_from_world*game.car.get_global_transform_interpolated(),Transform3D.IDENTITY) < 0.002,label+": on the ground the mud is drawn in the van's own frame")
    game.flight.start()
    Input.action_press("flight_up")
    await ticks(240)
    Input.action_release("flight_up")
    Input.action_press("Throttle")
    Input.action_press("Steer Left")
    var worst := 0.0
    var bank := 0.0
    for i in 240:
        await physics_frame
        await process_frame
        worst = maxf(worst,moved(skin_in_mud_frame(skin),parked))
        bank = maxf(bank,absf(game.flight.flight_roll))
    Input.action_release("Throttle")
    Input.action_release("Steer Left")
    check(game.flight.active and bank > 0.08,label+": the flying van really banks in the turn (%.2f rad)" % bank)
    check(worst < 0.01,label+": the mud stays on the same spots of the banked body (moved %.3f)" % worst)
    game._teleport(game.course.point_at(0.0)+Vector3.UP*0.63,game.course.yaw_at(0.0))
    await ticks(90)
    check(moved(skin_in_mud_frame(skin),parked) < 0.002,label+": after the flight the mud is where it was")

func _probe() -> void:
    game=load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene=game
    await ticks(30)
    game.reset_vehicle()
    await ticks(90)
    await fly_and_compare("van")
    game._set_eight_variant(0)
    await ticks(120)
    await fly_and_compare("8x8")
    quit(int(fails != 0))
