extends SceneTree
## Q switches the van's lights, O its fog lamps; brake, reverse and blinkers keep working.
const MobileQuality = preload("res://mobile_quality.gd")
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
    var lamps = car.get_node_or_null("VehicleLamps")
    if lamps==null or not ("headlights_on" in lamps) or not InputMap.has_action("toggle_lights") or not InputMap.has_action("toggle_fog"):
        check(false,"light switch actions and lamp state exist")
        quit(1)
        return
    var atmosphere := game.get_node("DayNight")
    await ticks(30)
    check(lamps.headlights_on and not lamps.fog_on,"lights on and fog off by default")
    check(lamps.fog_beams.size()==2 and lamps.groups.has("fog_front") and lamps.groups.has("fog_rear"),"fog lenses and two fog beams are mounted")
    check(lamps.energy("head")>1.0 and lamps.energy("tail")>0.5 and lamps.energy("corner_l")>0.2,"default lamps glow")
    await key(KEY_Q)
    await ticks(10)
    check(not lamps.headlights_on and lamps.energy("head")==0.0 and lamps.energy("tail")==0.0 and lamps.energy("corner_l")==0.0 and lamps.energy("corner_r")==0.0,"Q switches head, tail and corner lenses off")
    Input.action_press("Brakes")
    await ticks(25)
    check(lamps.energy("tail")>2.0,"brake lights still work with lights off")
    Input.action_release("Brakes")
    await ticks(25)
    check(lamps.energy("tail")==0.0,"tail dark again after braking")
    Input.action_press("drive_backward")
    await ticks(45)
    check(lamps.energy("reverse")>1.0,"reverse lenses still work with lights off")
    Input.action_release("drive_backward")
    Input.action_press("Steer Left")
    var lit := false
    var dark := false
    for i in 156:
        await physics_frame
        lit = lit or lamps.energy("blinker_l")>0.6
        dark = dark or lamps.energy("blinker_l")<0.01
    check(lit and dark,"left blinker still flashes with lights off")
    Input.action_release("Steer Left")
    await ticks(200)
    await key(KEY_L)
    await ticks(170)
    check(atmosphere.enabled and lamps.beams.all(func(b: SpotLight3D) -> bool: return not b.visible),"at night lights off hides every beam")
    await key(KEY_Q)
    await ticks(10)
    check(lamps.headlights_on and lamps.energy("head")>1.0 and lamps.beams.all(func(b: SpotLight3D) -> bool: return b.visible),"Q again restores head lenses and night beams")
    check(lamps.fog_beams.all(func(b: SpotLight3D) -> bool: return not b.visible) and lamps.energy("fog_front")==0.0,"fog is dark until O")
    await key(KEY_O)
    await ticks(10)
    check(lamps.fog_on and lamps.energy("fog_front")>1.0 and lamps.energy("fog_rear")>1.0,"O lights front and rear fog lenses")
    check(lamps.fog_beams.all(func(b: SpotLight3D) -> bool: return b.visible and not b.shadow_enabled and b.spot_range>=27.0),"fog beams show at night, no shadows")
    await key(KEY_L)
    await ticks(170)
    check(not atmosphere.enabled and lamps.fog_on and lamps.energy("fog_front")>1.0 and lamps.fog_beams.all(func(b: SpotLight3D) -> bool: return not b.visible),"by day fog lenses glow but beams are hidden")
    MobileQuality.apply(game)
    check(lamps.fog_beams.all(func(b: SpotLight3D) -> bool: return not b.shadow_enabled and b.spot_range<=MobileQuality.HEADLIGHT_REACH),"phone profile: fog beams without shadows, range within reach")
    await key(KEY_O)
    await ticks(10)
    check(not lamps.fog_on and lamps.energy("fog_front")==0.0 and lamps.energy("fog_rear")==0.0,"O again switches fog off")
    if game.touch_ui:
        var actions := {}
        var buttons: Array[TouchScreenButton] = []
        for b in game.find_children("*","TouchScreenButton",true,false):
            buttons.append(b)
            actions[String(b.action)] = b
        check(actions.has("toggle_lights") and actions.has("toggle_fog"),"touch UI has light and fog buttons")
        var overlap := false
        for name in ["toggle_lights","toggle_fog"]:
            if not actions.has(name):
                continue
            var a: TouchScreenButton = actions[name]
            var ra := Rect2(a.position-a.shape.size*0.5,a.shape.size)
            for other in buttons:
                if other==a:
                    continue
                var rb := Rect2(other.position-other.shape.size*0.5,other.shape.size)
                if ra.intersects(rb):
                    overlap = true
                    print("overlap ",name," with ",other.name)
        check(not overlap,"new touch buttons overlap no other button")
    quit(int(fails!=0))
