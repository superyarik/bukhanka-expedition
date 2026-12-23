extends SceneTree
## In daylight the van's lamps work like a real car with dipped beams on: lit head and tail
## lenses, stop lamps, reversing lamps and turn signals. Only the light-casting beams wait for dusk.
var game: Node3D
var lamps: Node3D
var fails := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, label: String) -> void:
    print(("PASS " if yes else "FAIL ")+label)
    fails += int(not yes)

func ticks(n: int) -> void:
    for frame in n:
        await physics_frame

func blinks(side: String, other: String) -> bool:
    var lit := false
    var dark := false
    var other_quiet := true
    for i in 156:
        await physics_frame
        lit = lit or lamps.energy(side)>0.6
        dark = dark or lamps.energy(side)<0.01
        other_quiet = other_quiet and lamps.energy(other)==0.0
    return lit and dark and other_quiet

func _probe() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    lamps = game.car.get_node("VehicleLamps")
    await ticks(30)
    check(not game.day_night.enabled,"the game starts in daylight")
    check(lamps.energy("head")>1.0 and lamps.energy("tail")>0.0 and lamps.energy("corner_l")>0.0 and lamps.energy("corner_r")>0.0,
        "daylight: head lenses and running lights are lit")
    check(lamps.beams.all(func(beam: SpotLight3D) -> bool: return not beam.visible) and not lamps.tail_pool.visible,
        "daylight: no light-casting beams")
    var base_tail: float = lamps.energy("tail")
    check(lamps.energy("stop")==0.0,"daylight: stop lamps are dark off the brake")
    Input.action_press("Brakes")
    await ticks(25)
    check(lamps.energy("stop")>2.0 and is_equal_approx(lamps.energy("tail"),base_tail),"daylight: stop lamps light up when braking, tail lamps stay as they were")
    Input.action_release("Brakes")
    await ticks(25)
    check(lamps.energy("stop")==0.0 and is_equal_approx(lamps.energy("tail"),base_tail),"daylight: stop lamps go dark after braking")
    Input.action_press("drive_backward")
    await ticks(45)
    check(game.car.current_gear == -1 and lamps.energy("reverse")>1.0,"daylight: reversing lamps light up")
    Input.action_release("drive_backward")
    Input.action_press("Steer Left")
    check(await blinks("blinker_l","blinker_r"),"daylight: left turn signal blinks")
    Input.action_release("Steer Left")
    await ticks(200)
    check(lamps.energy("blinker_l")==0.0,"daylight: turn signal self-cancels once centered")
    Input.action_press("Steer Right")
    check(await blinks("blinker_r","blinker_l"),"daylight: right turn signal blinks")
    Input.action_release("Steer Right")
    print("DAY_LAMPS failures=",fails)
    quit(1 if fails else 0)
