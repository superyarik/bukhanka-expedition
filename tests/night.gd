extends SceneTree
var game: Node3D
var car: Vehicle
var fails := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, label: String) -> void:
    print(("PASS " if yes else "FAIL ")+label)
    fails += int(not yes)

func ticks(n: int) -> void:
    for frame in n:
        await physics_frame

func key(c: Key) -> void:
    var e := InputEventKey.new()
    e.physical_keycode = c
    e.pressed = true
    Input.parse_input_event(e)
    await ticks(5)
    e = InputEventKey.new()
    e.physical_keycode = c
    Input.parse_input_event(e)
    await ticks(5)

func _probe() -> void:
    game=load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene=game
    car=game.car
    var lamps := car.get_node_or_null("VehicleLamps")
    if lamps==null:
        check(false,"actual van has a light rig")
        quit(1)
        return
    var atmosphere := game.get_node("DayNight")
    await ticks(30)
    check(not atmosphere.enabled and not lamps.beams[0].visible,"normal daylight starts without light-casting beams")
    var day_ambient: float = atmosphere.env.ambient_light_energy
    # A PC draws the night beforehand, hidden, so that the first L does not hold the picture (lab._rehearse_night).
    var coming: Array = game._night_settings()
    check(coming.size()==3 and coming.all(func(s: Array) -> bool: return s[0].get(s[1])!=s[2]),"the lamps of the coming night do not burn by day")
    await key(KEY_L)
    await ticks(165)
    var burning: Array = game.find_children("*","SpotLight3D",true,false).filter(func(lamp: SpotLight3D) -> bool: return lamp.is_visible_in_tree())
    check(coming.all(func(s: Array) -> bool: return s[0].get(s[1])==s[2]) and coming.all(func(s: Array) -> bool: return s[0] in burning) and burning.size()==coming.size(),"the night is drawn beforehand with the lamps that L lights: %s" % [burning])
    check(atmosphere.enabled and atmosphere.env.ambient_light_energy<day_ambient*0.41,"L actually transitions the world to night")
    check(lamps.beams.size()==2 and lamps.beams.all(func(beam: SpotLight3D) -> bool: return beam.visible and beam.spot_range>=115.0 and beam.light_energy>=7.0 and (-beam.transform.basis.z).z < -0.97),"two real high-power forward beams exceed 115 m")
    check(lamps.groups.size()==10 and lamps.groups["stop"].size()==1 and lamps.groups["tail"].size()==1 and lamps.energy("head")>1.0 and lamps.energy("tail")>0.0 and lamps.energy("corner_l")>0.0 and lamps.energy("corner_r")>0.0,"original forward lenses and running lights light up")
    var base_tail: float = lamps.energy("tail")
    Input.action_press("Brakes")
    await ticks(25)
    check(lamps.energy("stop")>2.0 and lamps.groups["stop"].all(func(m: StandardMaterial3D) -> bool: return m.emission_energy_multiplier>2.0),"service brake lights up the middle sections of the rear clusters")
    check(is_equal_approx(lamps.energy("tail"),base_tail) and lamps.groups["tail"].all(func(m: StandardMaterial3D) -> bool: return is_equal_approx(m.emission_energy_multiplier,base_tail)),"the lower sections stay tail lamps while braking")
    Input.action_release("Brakes")
    await ticks(25)
    check(lamps.energy("stop")==0.0 and is_equal_approx(lamps.energy("tail"),base_tail),"stop release darkens the middle sections, tail lamps stay")
    Input.action_press("drive_backward")
    await ticks(45)
    check(car.current_gear == -1 and lamps.energy("reverse")>1.0 and lamps.reverse_pool.visible,"reverse request in automatic switches on both white lenses and rear illumination")
    Input.action_release("drive_backward")
    Input.action_press("Steer Left")
    var lit := false
    var dark := false
    var never_right := true
    for i in 156:
        await physics_frame
        lit = lit or lamps.energy("blinker_l")>0.6
        dark = dark or lamps.energy("blinker_l")<0.01
        never_right = never_right and lamps.energy("blinker_r")==0.0
    check(lit and dark and never_right,"left steering blinks only left front side and rear lenses")
    Input.action_release("Steer Left")
    await ticks(200)
    check(lamps.energy("blinker_l")==0.0,"turn signal self-cancels once centered")
    Input.action_press("Steer Right")
    lit = false
    dark = false
    var never_left := true
    for i in 156:
        await physics_frame
        lit = lit or lamps.energy("blinker_r")>0.6
        dark = dark or lamps.energy("blinker_r")<0.01
        never_left = never_left and lamps.energy("blinker_l")==0.0
    check(lit and dark and never_left,"right steering blinks only the right original lenses")
    Input.action_release("Steer Right")
    await key(KEY_J)
    await ticks(165)
    check(game.winter.enabled and atmosphere.enabled and lamps.beams[0].visible and atmosphere.env.ambient_light_energy < day_ambient*0.50,"blizzard and night coexist without blowing out lighting")
    await key(KEY_L)
    await ticks(170)
    check(not atmosphere.enabled and game.winter.enabled and not lamps.beams[0].visible and is_equal_approx(lamps.energy("tail"),0.62),"day returns without switching winter off; beams go dark, running lights stay on")
    if game.touch_ui:
        check(is_instance_valid(game.night_button_label),"touch UI has night button")
    quit(int(fails!=0))
