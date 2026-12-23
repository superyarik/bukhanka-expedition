extends SceneTree
## Phone UI: five translucent driving buttons stay on screen, the rest hides behind the ☰ button.
var game: Node3D
var fails := 0
const MENU := ["mode","overview","switch_mode","reset_car","full_map","toggle_night","toggle_winter","toggle_fullscreen","toggle_taxi","toggle_lights","toggle_fog","toggle_tilt","cycle_assist","toggle_transmission","toggle_flight"]
const MAIN := ["Steer Left","Steer Right","touch_throttle","touch_brakes","touch_reverse"]

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, label: String) -> void:
    print(("PASS " if yes else "FAIL ")+label)
    fails += int(not yes)

func ticks(n: int) -> void:
    for frame in n:
        await physics_frame

func btn(action: String) -> TouchScreenButton:
    for b in game.find_children("*","TouchScreenButton",true,false):
        if String(b.action)==action:
            return b
    return null

func shown(action: String) -> bool:
    var b := btn(action)
    return b!=null and b.visible

func rect_of(b: TouchScreenButton) -> Rect2:
    return Rect2(b.position-b.shape.size*0.5,b.shape.size)

func fill_alpha(b: TouchScreenButton) -> float:
    return (b.get_child(0) as Polygon2D).color.a

func label_alpha(b: TouchScreenButton) -> float:
    var l := b.get_child(1) as Label
    return l.modulate.a*l.get_theme_color("font_color").a

func press(action: String) -> void:
    Input.action_press(action)
    await ticks(3)
    Input.action_release(action)
    await ticks(4)

func touch(i: int, p: Vector2, down: bool) -> void:
    var e := InputEventScreenTouch.new()
    e.index = i
    e.position = p
    e.pressed = down
    root.push_input(e,true)

## Every pair of the given buttons is disjoint.
func disjoint(names: Array, tag: String) -> void:
    var ok := true
    for i in names.size():
        for j in range(i+1,names.size()):
            var a := btn(names[i])
            var b := btn(names[j])
            if a!=null and b!=null and rect_of(a).intersects(rect_of(b)):
                ok = false
                print("overlap ",names[i]," with ",names[j]," ",rect_of(a)," ",rect_of(b))
    check(ok,tag)

func _probe() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    await ticks(30)
    if not game.touch_ui:
        check(btn("touch_menu")==null,"no menu button off the phone")
        check(not ("touch_menu_open" in game) or not game.touch_menu_open,"menu stays closed off the phone")
        quit(int(fails!=0))
        return
    check(InputMap.has_action("touch_menu") and InputMap.action_get_events("touch_menu").is_empty(),"touch_menu action exists without a key")
    check(not game.touch_menu_open and shown("touch_menu"),"menu starts closed and its button is shown")
    check(MAIN.all(func(a: String) -> bool: return shown(a)),"driving buttons are shown at start")
    check(MENU.all(func(a: String) -> bool: return not shown(a)),"menu buttons are hidden at start")
    for a in MAIN:
        var b := btn(a)
        check(fill_alpha(b)<=0.5 and label_alpha(b)<=0.5 and fill_alpha(b)>=0.2 and label_alpha(b)>=0.3,a+" is translucent but readable at rest ("+str(fill_alpha(b))+"/"+str(label_alpha(b))+")")
    # pressing a driving button lights it up
    var gas := btn("touch_throttle")
    var rest_fill := fill_alpha(gas)
    var rest_label := label_alpha(gas)
    touch(0,rect_of(gas).get_center(),true)
    await ticks(3)
    check(fill_alpha(gas)>rest_fill+0.2 and label_alpha(gas)>rest_label+0.2,"pressed button is brighter")
    touch(0,rect_of(gas).get_center(),false)
    await ticks(3)
    check(is_equal_approx(fill_alpha(gas),rest_fill) and is_equal_approx(label_alpha(gas),rest_label),"released button dims again")
    # swipe over the hidden light button turns the camera, over the open one it does not
    var light_spot := Vector2(69,380)
    touch(0,light_spot,true)
    check(game.camera_touches.has(0),"menu closed: a swipe starting on the hidden light button orbits the camera")
    touch(0,light_spot,false)
    await press("touch_menu")
    check(game.touch_menu_open,"touch_menu opens the menu")
    for a in ["mode","overview","switch_mode","reset_car","full_map","toggle_night","toggle_winter","toggle_fullscreen","toggle_lights","toggle_fog","cycle_assist","toggle_transmission"]:
        check(shown(a),a+" is shown with the menu open")
    touch(0,light_spot,true)
    check(not game.camera_touches.has(0),"menu open: a touch on the light button does not start a swipe")
    touch(0,light_spot,false)
    check(game.free_mode and shown("toggle_tilt") and shown("toggle_taxi") and shown("toggle_flight"),"free ride: tilt, taxi and flight buttons shown in the menu")
    check(btn("flight_cut_engines").visible==false and not shown("flight_up") and not shown("flight_down"),"no flight controls on the ground")
    # the top row keeps the rects it has on main; the menu button is clear of the row, the speed panel and the minimap
    var main_rects := {"mode":Rect2(627,16,127,53),"overview":Rect2(761,16,57,53),"switch_mode":Rect2(824,16,61,53),"reset_car":Rect2(891,16,52,53)}
    for a in main_rects:
        check(rect_of(btn(a))==main_rects[a],a+" keeps its old rect "+str(rect_of(btn(a))))
    var menu_rect := rect_of(btn("touch_menu"))
    var speed_panel := Rect2(395,12,217,70)
    var minimap_rect := Rect2(864,86,79,136)
    check(not menu_rect.grow(7.9).intersects(speed_panel) and not menu_rect.grow(7.9).intersects(minimap_rect),"menu button is 8 px from the speed panel and the minimap "+str(menu_rect))
    var near := true
    for a in MAIN+MENU+["flight_cut_engines","flight_up","flight_down","garage_swap","trailer_hitch","gear_up","gear_down"]:
        if btn(a)!=null and menu_rect.grow(7.9).intersects(rect_of(btn(a))):
            near = false
            print("too close: ",a)
    check(near,"menu button is 8 px from every other touch button")
    disjoint(MAIN+["touch_menu"]+MENU+["flight_cut_engines","flight_up","flight_down","garage_swap","trailer_hitch","gear_up","gear_down"],"no two buttons overlap anywhere (menu open)")
    # «КАРТА» goes through the map and the two pages of the logbook; the menu stays open, the side buttons make room
    var pages := []
    for step in 4:
        await press("full_map")
        pages.append([game.full_map,game.map_page,shown("full_map"),shown("toggle_lights") or shown("toggle_fog") or shown("toggle_tilt") or shown("cycle_assist")])
    check(pages==[[true,0,true,false],[true,1,true,false],[true,2,true,false],[false,0,true,true]],"«КАРТА»: map, logbook, routes, closed (%s)" % [pages])
    await press("touch_menu")
    check(not game.touch_menu_open and MENU.all(func(a: String) -> bool: return not shown(a)),"second press hides the menu again")
    await ticks(5)
    check(not shown("toggle_flight") and not shown("toggle_taxi"),"free ride, menu closed: flight and taxi hidden")
    await press("touch_menu")
    await ticks(3)
    check(shown("toggle_flight") and shown("toggle_taxi") and shown("toggle_tilt"),"free ride, menu open: flight, taxi, tilt shown")
    await press("touch_menu")
    await press("toggle_flight")
    await ticks(30)
    check(game.flight.active,"flight started")
    await ticks(10)
    check(shown("toggle_flight") and shown("flight_up") and shown("flight_down"),"flight, menu closed: flight button, up and down shown")
    check(not shown("flight_cut_engines"),"flight, menu closed: engine cut hidden")
    check(MENU.filter(func(a: String) -> bool: return a!="toggle_flight").all(func(a: String) -> bool: return not shown(a)),"flight, menu closed: menu buttons hidden")
    disjoint(MAIN+["touch_menu","toggle_flight","flight_up","flight_down"],"flight, menu closed: nothing overlaps")
    await press("touch_menu")
    await ticks(3)
    check(shown("flight_cut_engines") and shown("flight_up") and shown("toggle_flight"),"flight, menu open: engine cut appears")
    check(not shown("toggle_taxi"),"flight, menu open: taxi stays hidden")
    disjoint(MAIN+["touch_menu"]+MENU+["flight_cut_engines","flight_up","flight_down"],"flight, menu open: nothing overlaps")
    await press("touch_menu")
    await press("toggle_flight")
    await ticks(240)
    # race: situational rules still apply with the menu open
    await press("switch_mode")
    await press("touch_menu")
    await ticks(3)
    check(not game.free_mode and not shown("toggle_taxi") and not shown("toggle_flight") and shown("toggle_tilt"),"race, menu open: taxi and flight stay hidden, tilt steers here too")
    check(shown("toggle_lights") and shown("mode"),"race, menu open: the other menu buttons are shown")
    # garage, trailer, manual gearbox: geometry of every button that can show together
    for b in [btn("garage_swap"),btn("trailer_hitch"),btn("gear_up"),btn("gear_down")]:
        check(b!=null,"situational button exists")
    var all := MAIN+["touch_menu"]+MENU+["garage_swap","trailer_hitch","gear_up","gear_down"]
    disjoint(all,"garage, trailer and manual gearbox buttons overlap nothing (menu open)")
    # a browser gives no tilt reading: the tilt button waits for the first one
    game.tilt_answers = false
    game.tilt.gravity_source = func() -> Vector3: return Vector3.ZERO
    await ticks(3)
    check(not shown("toggle_tilt"),"no tilt reading yet: the tilt button stays hidden")
    game.tilt.gravity_source = func() -> Vector3: return Vector3(0,-9.8,0)
    await ticks(3)
    check(shown("toggle_tilt"),"the first tilt reading brings the tilt button back")
    game.tilt.gravity_source = func() -> Vector3: return Vector3.ZERO
    await ticks(3)
    check(shown("toggle_tilt"),"a sensor that has answered once keeps its button")
    quit(int(fails!=0))
