extends SceneTree
## Phone UI: five translucent driving buttons stay on screen, the rest hides behind the ☰ button.
const MobileQuality = preload("res://mobile_quality.gd")
var game: Node3D
var fails := 0
const MENU := ["mode","overview","switch_mode","reset_car","full_map","toggle_night","toggle_winter","toggle_fullscreen","toggle_taxi","toggle_lights","toggle_fog","toggle_tilt","cycle_assist","graphics_menu","toggle_transmission","toggle_flight"]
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
    return (b.get_child(0) as ColorRect).color.a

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

## A finger as the system sends it, with the mouse that follows the first one. `at` in the units of the HUD.
func finger(i: int, at: Vector2, down: bool) -> void:
    var e := InputEventScreenTouch.new()
    e.index = i
    e.position = root.get_final_transform()*at
    e.pressed = down
    Input.parse_input_event(e)
    await ticks(3)

## The system takes the finger away: «back» from the edge, a notice from above.
func lost(i: int, at: Vector2) -> void:
    var e := InputEventScreenTouch.new()
    e.index = i
    e.position = root.get_final_transform()*at
    e.canceled = true
    Input.parse_input_event(e)
    await ticks(3)

func tap(at: Vector2) -> void:
    await finger(3,at,true)
    await finger(3,at,false)

func swipe(i: int, at: Vector2, by: Vector2) -> void:
    var e := InputEventScreenDrag.new()
    e.index = i
    e.position = root.get_final_transform()*(at+by)
    e.relative = by
    Input.parse_input_event(e)
    await ticks(3)

func middle(action: String) -> Vector2:
    return rect_of(btn(action)).get_center()

func in_menu() -> bool:
    return game.graphics_menu!=null and game.graphics_menu.visible

## «ГРАФИКА» in the open ☰: real fingers, some of them on the pedals when it opens.
func graphics_menu() -> void:
    var car: Vehicle = game.car
    check(game.graphics_menu==null,"graphics: nothing of the menu exists before its first opening")
    await finger(0,middle("touch_throttle"),true)
    await finger(1,middle("Steer Left"),true)
    for i in 600: # until it rolls: a standing van is braked by the menu
        await physics_frame
        if i>20 and car.linear_velocity.length()>2.0: break
    check(car.throttle_input>0.5 and car.steering_input>0.1,"graphics: one finger on the gas, one on the wheel (%.2f, %.2f)" % [car.throttle_input,car.steering_input])
    await finger(2,middle("graphics_menu"),true)
    await finger(2,middle("graphics_menu"),false)
    check(in_menu(),"graphics: «ГРАФИКА» opens the menu")
    if not in_menu():
        return
    var menu: Control = game.graphics_menu
    await ticks(40)
    check(car.throttle_input==0.0 and absf(car.steering_input)<0.01 and car.brake_input==0.0 and car.linear_velocity.length()>1.0,"graphics: the pedals and the wheel are let go under the fingers, the van rolls on (%.2f, %.2f, %.1f m/s)" % [car.throttle_input,car.steering_input,car.linear_velocity.length()])
    check(not shown("toggle_lights") and not shown("toggle_tilt") and not shown("cycle_assist") and not shown("graphics_menu"),"graphics: the side buttons make room, as for the map")
    await finger(0,middle("touch_throttle"),false)
    await finger(1,middle("Steer Left"),false)
    check(in_menu() and menu.picked==game.graphics.choice,"graphics: lifting them picks nothing and closes nothing")
    for i in 4:
        check(menu.row(i).size.y>=44.0,"graphics: row %d is high enough for a finger (%.0f)" % [i,menu.row(i).size.y])
    check(menu.APPLY.size.y>=44.0 and menu.CANCEL.size.y>=44.0 and not menu.APPLY.intersects(menu.CANCEL),"graphics: so are «Применить» and «Отмена»")
    # New fingers on the pedals, on ☰ and on the menu itself: none reaches the game.
    var before := [game.camera_mode,game.orbit_yaw,game.orbit_pitch,game.zoom_factor,game.touch_menu_open,game.mode]
    for action: String in ["touch_throttle","touch_brakes","Steer Right","touch_menu","mode"]:
        await finger(0,middle(action),true)
        check(not Input.is_action_pressed(action) and not btn(action).is_pressed(),"graphics: a finger on %s does not press it" % action)
        await swipe(0,middle(action),Vector2(40,-30))
        await finger(0,Vector2(480,100),false)
    await finger(0,Vector2(480,100),true)
    await finger(1,Vector2(300,100),true)
    await swipe(0,Vector2(480,100),Vector2(90,40))
    await swipe(1,Vector2(300,100),Vector2(-60,40))
    await finger(0,Vector2(480,100),false)
    await finger(1,Vector2(300,100),false)
    check(game.camera_touches.is_empty() and before==[game.camera_mode,game.orbit_yaw,game.orbit_pitch,game.zoom_factor,game.touch_menu_open,game.mode] and in_menu(),"graphics: and swipes over the menu do not turn the camera")
    # Rows, on all shapes of a screen.
    for window: Vector2i in [Vector2i(1200,540),Vector2i(1024,768),Vector2i(960,540)]:
        root.size = window
        await ticks(2)
        var picked: Array[StringName] = []
        for i in [3,0,2,1]:
            await tap(menu.row(i).get_center())
            picked.append(menu.picked)
        check(picked==[&"ultra",&"auto",&"balanced",&"mobile"],"graphics: %s: each row takes its finger %s" % [window,picked])
    await finger(0,menu.row(3).get_center(),true)
    await finger(0,menu.row(0).get_center(),false)
    check(menu.picked==&"mobile","graphics: a finger that slides off its row picks nothing")
    await finger(0,middle("touch_throttle"),true)
    await tap(menu.row(3).get_center())
    await finger(0,middle("touch_throttle"),false)
    check(menu.picked==&"ultra" and in_menu(),"graphics: a second finger picks while the first rests on the gas")
    check(("перезапуска" in menu.words())==MobileQuality.wanted(),"graphics: a phone says that the shadows wait for the next start: «%s»" % menu.words())
    var choice: StringName = game.graphics.choice
    # A finger that the system takes away has chosen nothing.
    for at: Vector2 in [menu.APPLY.get_center(),menu.row(0).get_center(),menu.CANCEL.get_center(),Vector2(5,300)]:
        await finger(0,at,true)
        await lost(0,at)
        check(in_menu() and not game.graphics.busy and game.graphics.choice==choice and menu.picked==&"ultra" and menu._under==&"","graphics: a finger at %s that the system takes away does nothing" % at)
    for at: Vector2 in [menu.APPLY.get_center(),Vector2(5,300)]:
        for down: bool in [true,false]:
            var e := InputEventMouseButton.new()
            e.button_index = MOUSE_BUTTON_LEFT
            e.position = root.get_final_transform()*at
            e.pressed = down
            e.canceled = not down
            Input.parse_input_event(e)
            await ticks(3)
        check(in_menu() and not game.graphics.busy and game.graphics.choice==choice and menu._under==&"","graphics: nor does a mouse button at %s" % at)
    if not in_menu(): # so that the rest can be checked
        await tap(middle("graphics_menu"))
        menu._pick(&"ultra")
    await tap(menu.CANCEL.get_center())
    check(not in_menu() and game.graphics.choice==choice and not game.graphics.busy,"graphics: «Отмена» changes nothing")
    check(game.touch_menu_open and shown("graphics_menu"),"graphics: ☰ is as it was")
    await finger(0,middle("touch_throttle"),true)
    await finger(1,middle("Steer Left"),true)
    await ticks(20)
    check(car.throttle_input>0.5 and car.steering_input>0.1,"graphics: afterwards the same pedals work again (%.2f, %.2f)" % [car.throttle_input,car.steering_input])
    await finger(0,middle("touch_throttle"),false)
    await finger(1,middle("Steer Left"),false)
    await tap(middle("graphics_menu"))
    await tap(middle("touch_menu"))
    check(not in_menu() and game.touch_menu_open,"graphics: a tap beside the menu, on «✕» too, closes only the menu")
    # The tilt waits meanwhile.
    var gravity: Callable = game.tilt.gravity_source
    var on: bool = game.tilt.enabled
    game.tilt.enabled = true
    game.tilt.calibrate(Vector3(0,-9.8,0))
    game.tilt.gravity_source = func() -> Vector3: return Vector3(5,-8.4,0)
    await ticks(40)
    var turned: float = car.steering_input
    await tap(middle("graphics_menu"))
    await ticks(40)
    check(turned<-0.3 and absf(car.steering_input)<0.01,"graphics: the tilt does not steer under the menu (%.2f, then %.2f)" % [turned,car.steering_input])
    # Back on Android leaves the menu, not the game.
    check(not quit_on_go_back,"graphics: with the menu open «back» does not leave the game")
    root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
    if not quit_on_go_back: # else the run would end here, without a word
        root.go_back_requested.emit()
    await ticks(40)
    check(not in_menu() and car.steering_input<-0.3,"graphics: «back» closes the menu, the game goes on and the tilt steers again")
    check(quit_on_go_back,"graphics: the next «back» leaves the game as ever")
    game.tilt.enabled = on
    game.tilt.gravity_source = gravity
    await tap(middle("graphics_menu"))
    await tap(menu.row(2).get_center())
    await tap(menu.APPLY.get_center())
    while game.graphics.busy:
        await process_frame
    await ticks(4)
    check(not in_menu() and game.graphics.choice==&"balanced","graphics: «Применить» brings «Сбалансированный» and closes the menu")
    await ticks(120)

## In the air: the finger on «ВЫШЕ» and the tilt.
func graphics_in_flight() -> void:
    await finger(0,middle("flight_up"),true)
    check(Input.is_action_pressed("flight_up"),"graphics: a finger on «ВЫШЕ»")
    await press("graphics_menu")
    await ticks(10)
    check(in_menu() and not Input.is_action_pressed("flight_up") and game.flight.active,"graphics: in flight the menu lets go of «ВЫШЕ» too")
    await finger(0,middle("flight_up"),false)
    await press("graphics_menu")
    check(not in_menu(),"graphics: and closes again")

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
    for a in ["mode","overview","switch_mode","reset_car","full_map","toggle_night","toggle_winter","toggle_fullscreen","toggle_lights","toggle_fog","cycle_assist","graphics_menu","toggle_transmission"]:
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
        pages.append([game.full_map,game.map_page,shown("full_map"),shown("toggle_lights") or shown("toggle_fog") or shown("toggle_tilt") or shown("cycle_assist") or shown("graphics_menu")])
    check(pages==[[true,0,true,false],[true,1,true,false],[true,2,true,false],[false,0,true,true]],"«КАРТА»: map, logbook, routes, closed (%s)" % [pages])
    await graphics_menu()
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
    await graphics_in_flight()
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
