extends "res://tests/bus.gd"
## Every way out of a bus lap, with the door shut and in the middle of an exchange: the pedals are free, the door is
## shut, the sharks are in the pool or on their seats. Then T, the refusals, the taxi, the trailer and the 8x8.
const BOAT := 2

func _probe() -> void:
    if not start_game():
        return
    await seconds(0.5)
    car.freeze = true
    await _table()
    await _rescue()
    await _rescue_at_the_start()
    await _hinge()
    await _taxi_key()
    await _taxi_mode()
    await _refusals()
    await _trailer()
    await _eight()
    await _streak()
    await _timeout()
    _budget()
    print("BUS EXITS failures=",failures)
    quit(int(failures!=0))

## [name, action, the lap goes on]
func _table() -> void:
    var exits := [
        ["a teleport",func() -> void: game._teleport(spot("lug"),0.0),true],
        ["R",func() -> void: await press("reset_car"),true],
        ["N",func() -> void: await press("new_run"),true],
        ["E",func() -> void: await press("switch_mode"),false],
        ["Tab",func() -> void: await press("next_stage"),false],
        ["a training key",func() -> void: await press("stage_1"),false],
        ["the taxi switched on",func() -> void: game.taxi.set_enabled(true),false],
        ["a trailer",func() -> void: couple(),false],
        ["another vehicle",func() -> void: game._set_eight_variant(0),false],
        ["a flight",func() -> void: game.flight.start(),false],
        ["T",func() -> void: await press("toggle_taxi"),false],
        ["240 s without a stop",func() -> void: bus._idle = 239.9,false]
    ]
    for one: Array in exits:
        for open: bool in [false,true]:
            await lap()
            # One gets out here and two get in.
            place("khutor")
            await ticks(3)
            if open:
                await seconds(1.2)
            else:
                await exchange()
                await quiet()
            var label := "%s, the door %s" % [one[0],"open" if open else "shut"]
            check(bus.active() and bus.locked()==open and bus.sharks.moving()==open and (game.taxi.hinge.rotation.y>1.0)==open,label+": ready")
            var stays: bool = one[2]
            listen()
            game.last_safe = spot("lug") # a stop of another route
            await (one[1] as Callable).call()
            await ticks(2)
            if one[0]=="T" and open:
                check(bus.active() and bus.locked() and heard=="Подожди, пока закроется дверь",label+": T only asks to wait (%s)" % heard)
                await exchange()
                stays = true
            elif one[0].begins_with("240"):
                await seconds(4.0)
            check(not bus.locked() and game.taxi.hinge.rotation.y==0.0 and not bus.sharks.moving(),label+": the door is shut and nobody is on the way")
            if stays:
                var aboard: int = bus.run.seats.filter(func(shark: Variant) -> bool: return shark!=null).size()
                check(bus.active() and aboard==3 and riders()==aboard and bus.target()==Routes.STOPS.square.park,label+": the lap goes on with %d aboard" % riders())
            else:
                check(idle(),label+": the lap is off and the cabin is empty")
                check(not bus.run.queues.any(func(queue: Array) -> bool: return queue.is_empty()),label+": the queues are fresh")
            check(game.flight.active or await pedals_work(),label+": the pedals are free")
            if one[0] in ["E","Tab","a training key"]:
                await seconds(3.0)
                check(heard_of("Маршрут").is_empty() and heard_of("Западный").is_empty(),label+": without a word (%s)" % [said])
            await _restore()

func _restore() -> void:
    game.flight.stop()
    game.taxi.set_enabled(false)
    game.trailer_rig.detach()
    if game.trailer_rig.home_free(game.trailer_rig.trailers[BOAT]):
        game.trailer_rig.park_home(game.trailer_rig.trailers[BOAT])
    game._set_eight_variant(-1)
    if not game.free_mode:
        await press("switch_mode")
    car.freeze = true
    await ticks(3)

## Puts the boat behind the van and couples it.
func couple() -> void:
    behind()
    game.trailer_rig._connect_hitch(game.trailer_rig.trailers[BOAT])

func behind() -> void:
    var rig: Node3D = game.trailer_rig
    var boat: RigidBody3D = rig.trailers[BOAT]
    var yaw := car.global_rotation.y-PI
    var back: Vector3 = -Vector3(sin(yaw),0.0,cos(yaw))*(rig.LENGTHS[BOAT]+rig.hitch_offset().z)
    boat.global_transform = Transform3D(Basis(Vector3.UP,yaw),car.global_position+back)
    PhysicsServer3D.body_set_state(boat.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,boat.global_transform)

## The price of a recovery, on wheels.
func _rescue() -> void:
    for sample: Array in [["reset_car","Возврат к ближайшему безопасному месту"],["new_run","Куда поедем?  ·  K открыть карту"]]:
        for open: bool in [false,true]:
            await lap()
            place("khutor")
            await ticks(3)
            if open:
                await seconds(1.2)
            else:
                await exchange()
            await quiet_with_door(open)
            game.last_safe = spot("lug")
            car.freeze = false
            await press(sample[0])
            var label := "%s, the door %s" % [sample[0],"open" if open else "shut"]
            check(bus.care.integrity==85.0 and bus.active(),label+": costs 15 (%.1f)" % bus.care.integrity)
            await seconds(3.0)
            check(bus.care.integrity==85.0 and bus.status().contains("КОМФОРТ 85 %"),label+": the jump and the drop cost nothing more (%.1f)" % bus.care.integrity)
            await seconds(3.0)
            check(said.find(sample[1])>=0 and said.find("Акул тряхнуло: комфорт −15 %")>said.find(sample[1]),label+": both messages are seen (%s)" % [said])
            car.freeze = true
    # The exchange at the last stop: everybody is out, so the lap is over and nobody was shaken.
    await lap()
    for id: String in ["khutor","square","opushka","pond","kordon"]:
        await serve(id)
    await quiet()
    place("proseka")
    await seconds(1.0)
    var laps: float = game.logbook.count("bus_laps")
    game.last_safe = spot("lug")
    await press("reset_car")
    check(idle() and game.logbook.count("bus_laps")==laps+1.0,"R at the last stop ends the lap with its result")
    await seconds(6.0)
    check(heard_of("Круг завершён").size()==1 and heard_of("комфорт 100 %").size()==1 and heard_of("тряхнуло").is_empty(),"without a price (%s)" % [said])

## `last_safe` is up to 2.5 s old: just after the start it is on the approach, farther than 11 m from the stop. A van
## that comes to the start from there has not driven the lap.
func _rescue_at_the_start() -> void:
    var stop: Dictionary = Routes.STOPS.proseka
    for before: int in [14,30]:
        await lap()
        game.last_safe = _along(stop,-before)
        game.last_safe_yaw = stop.yaw
        await press("reset_car")
        var label := "R to %d m before the start" % before
        for left in range(before,-1,-2):
            place("proseka",0.0,-left)
            await ticks(2)
        await seconds(0.3)
        check(bus.active() and not bus.locked() and bus.run.next==1 and bus.run.skipped==0,label+": the start stays served")
        place("proseka",0.0,10.0)
        await ticks(2)
        place("proseka")
        await ticks(3)
        check(bus.active() and not bus.locked(),label+": 10 m on and back too")
        place("proseka",0.0,12.0)
        await ticks(2)
        place("proseka")
        await ticks(3)
        check(bus.locked() and game.hint.text.contains("конечная"),label+": 12 m on lets it go")
        await exchange()
    await lap()
    game._teleport(_along(stop,14.0),stop.yaw)
    await ticks(3)
    check(bus.active() and bus._served==bus._start,"a jump of 14 m does not let the start go")
    place("proseka",0.0,26.0)
    await ticks(3)
    check(bus.active() and bus._served<0,"12 m of the way do")
    bus.leave()
    await ticks(3)

func _along(stop: Dictionary, ahead: float) -> Vector3:
    var at: Vector2 = stop.park-Vector2(sin(stop.yaw),cos(stop.yaw))*ahead
    return Vector3(at.x,game.course.sample(at.x,at.y)+0.5,at.y)

func quiet_with_door(open: bool) -> void:
    if open:
        listen()
    else:
        await quiet()

## The door belongs to the taxi too: whoever comes first, it ends shut, in the same frame.
func _hinge() -> void:
    var hinge: Node3D = game.taxi.hinge
    game.last_safe = spot("lug")
    for order: Array in [["the taxi first",[game.taxi.reset_ride,bus.teleported]],["the bus first",[bus.teleported,game.taxi.reset_ride]],["a recovery",[game._recover]]]:
        await lap("proseka",true)
        check(hinge.rotation.y>1.0,order[0]+": the door is open")
        for step: Callable in order[1]:
            step.call()
        check(hinge.rotation.y==0.0 and not bus.locked() and not bus.sharks.moving() and riders()==2,order[0]+": it is shut in the same frame")
        await seconds(0.3)
        check(hinge.rotation.y==0.0,order[0]+": and stays shut")
        bus.leave()

func _taxi_key() -> void:
    await lap()
    await quiet()
    await press("toggle_taxi")
    check(idle() and not game.taxi.enabled,"T leaves the lap and does not switch the taxi on")
    await quiet_words("Маршрут снят  ·  акулы пересели на другой автобус","T")
    check(idle(),"at the same stop no lap starts again")
    await _served_stop("where the lap was left")
    if game.touch_ui:
        await press("touch_menu")
        check(game.taxi_button_label.text=="ТАКСИ","after the lap the button is the taxi again (%s)" % game.taxi_button_label.text)
        await press("touch_menu")
    await press("toggle_taxi")
    check(game.taxi.enabled and idle(),"the second T switches the taxi on")
    await press("toggle_taxi")
    await ticks(3)
    check(not game.taxi.enabled and idle(),"the third one switches it off, still without a lap")
    # The call to start waits behind another message: it must not come out after the lap.
    await lap("proseka",true)
    await exchange()
    await quiet()
    bus.leave()
    place("lug")
    await quiet()
    game._notify("") # the last message was the same as the next one
    listen()
    bus.seed = SEED
    game.notices.hold(20.0)
    place("proseka")
    await ticks(3)
    await exchange()
    bus.leave()
    game.notices._hold = 0.0
    await seconds(6.0)
    check(said==(["Маршрут снят  ·  акулы пересели на другой автобус"] as Array[String]),"the call to start that still waits is taken back (%s)" % [said])
    # From a stop that is behind.
    await lap()
    await serve("khutor")
    await serve("square")
    place("khutor")
    await ticks(3)
    await press("toggle_taxi")
    await seconds(0.5)
    check(idle(),"leaving at a stop behind does not start a lap there")
    place("khutor",0.0,12.0)
    await ticks(3)
    place("khutor")
    await ticks(3)
    check(bus.active(),"12 m away and back a new lap starts")
    await exchange()
    bus.leave()

func _taxi_mode() -> void:
    place("lug")
    await ticks(3)
    await press("toggle_taxi")
    place("proseka")
    await seconds(0.5)
    check(game.taxi.enabled and idle() and bus.sharks.visible_count()==0 and bus.hud()=="","with the taxi on no lap starts and no shark waits")
    check(bus.get_node("BusStops").is_visible_in_tree(),"the signs stay")
    var stop: Dictionary = game.taxi.stops[0]
    car.global_transform = Transform3D(Basis(Vector3.UP,stop.yaw),Vector3(stop.park.x,game.course.sample(stop.park.x,stop.park.y)+0.41,stop.park.y))
    await seconds(1.0)
    check(game.taxi.locked() and game.taxi.hinge.rotation.y>1.0,"the taxi opens the same door")
    await seconds(1.5)
    place("proseka")
    await seconds(0.5)
    check(is_instance_valid(game.taxi.passenger) and idle(),"a passenger of the taxi and a lap exclude each other")
    await press("toggle_taxi")
    place("lug")
    await ticks(3)

func _refusals() -> void:
    await lap()
    await quiet()
    place("lug")
    await ticks(2)
    await press("toggle_flight")
    check(not game.flight.active and bus.active() and heard=="Сойди с маршрута, чтобы взлететь  ·  "+("☰ → СОЙТИ" if game.touch_ui else "T"),"H (%s)" % heard)
    var trim: int = game.garage.active_id
    var pad: Vector2 = game.garage.approach(1)
    var hangar: Vector3 = game.mountain_fleet.select_transform(0).origin
    for one: Array in [["the garage",Vector3(pad.x,game.course.sample(pad.x,pad.y)+0.41,pad.y)],["the hangar",hangar+Vector3.UP*0.41]]:
        car.global_transform = Transform3D(Basis.IDENTITY,one[1])
        await ticks(4)
        check(game.garage.candidate(car.global_position)>=0 or game.mountain_fleet.candidate(car.global_position)>=0,"the van stands at "+one[0])
        check(game.hint.text.begins_with("МАРШРУТ 1  →  "),"%s: the hint stays with the lap (%s)" % [one[0],game.hint.text])
        await quiet() # the place may have just been found
        await press("garage_swap")
        check(heard=="Сначала закончи круг или сойди с маршрута","U at %s (%s)" % [one[0],heard])
        check(game.garage.active_id==trim and car.eight_by_eight_variant<0 and bus.active(),"the same van, the lap goes on")
    listen()
    await press("trailer_hitch")
    check(heard=="С пассажирами прицеп не цепляют" and game.trailer_rig.attached==null and bus.active(),"P (%s)" % heard)
    if game.touch_ui:
        place("lug")
        behind()
        await ticks(2)
        var offer: String = game.trailer_rig.status(true)
        check(bus.active() and offer.contains("Лодка") and not game.trailer_button.visible,"«СЦЕПКА» is hidden during a lap (%s)" % offer)
        bus.leave()
        await ticks(2)
        check(game.trailer_button.visible,"and is back after it")
        await _restore()
    bus.leave()

func _trailer() -> void:
    place("proseka",0.0,15.0)
    await ticks(3)
    couple()
    await ticks(3)
    var rig: Node3D = game.trailer_rig
    check(rig.attached!=null and game.hint.text.contains("Лодка") and game.hint.text==rig.status(game.touch_ui),"passing by with a trailer: the hint is about the trailer (%s)" % game.hint.text)
    await _restore()
    place("proseka",PI)
    await ticks(3)
    couple()
    await ticks(3)
    # The same place, turned with the trailer: only the rule of the trailer is left.
    place("proseka")
    await seconds(0.3)
    check(rig.attached!=null and idle() and await pedals_work(),"with a trailer no lap starts at the stop")
    await ticks(2)
    check(game.hint.text=="АВТОБУС  ·  с прицепом на маршрут нельзя","standing there the hint says no (%s)" % game.hint.text)
    var boat: RigidBody3D = rig.attached
    var straight := boat.global_basis
    boat.global_basis = car.global_basis
    var gear: int = car.current_gear
    car.current_gear = -1
    game._process(0.0)
    check(rig.reverse_blocked() and game.hint.text.begins_with("Большой угол сцепки"),"but the warning about a folded trailer comes first (%s)" % game.hint.text)
    car.current_gear = gear
    boat.global_basis = straight
    car.freeze = false
    car.linear_velocity = Vector3(0.0,0.0,1.5)
    game._process(0.0)
    check(game.hint.text==rig.status(game.touch_ui) and game.hint.text.contains("Остановись"),"rolling past, the trailer again (%s)" % game.hint.text)
    car.freeze = true
    await _restore()

func _eight() -> void:
    place("lug")
    game._set_eight_variant(0)
    place("proseka")
    await seconds(0.3)
    check(car.eight_by_eight_variant==0 and idle() and bus.hud()=="" and bus.sharks.visible_count()==0,"the 8x8 has no laps, no hint and no sharks")
    place("lug")
    game._set_eight_variant(-1)
    await ticks(3)

func _streak() -> void:
    var town: Node3D = game.cardboard_town
    place("lug")
    await quiet()
    for id: String in ["StarterHouse","Lookout"]:
        town._impact(car,town.get_node("Buildings/"+id),Vector3(0.0,0.0,5.0))
    await ticks(2)
    var before: int = game.trials.streak.count
    bus.seed = SEED
    place("proseka")
    await ticks(4)
    check(before==2 and bus.active() and game.trials.streak.count==0 and game.logbook.record("cardboard/streak")==2.0,"the lap closes a streak of %d and keeps it" % before)
    town._impact(car,town.get_node("Buildings/Kiosk"),Vector3(0.0,0.0,5.0))
    await seconds(6.0)
    check(game.trials.streak.count==0 and heard_of("Картон").is_empty(),"during the lap the streak does not grow, without a word (%s)" % [said])
    bus.leave()

func _timeout() -> void:
    await lap()
    await quiet()
    check(bus._idle>2.0 and bus._idle<4.0,"the clock runs from the last stop (%.1f s)" % bus._idle)
    bus._idle = 200.0
    await serve("khutor")
    check(bus.active() and bus._idle<1.0,"a stop starts it again (%.1f s)" % bus._idle)
    await quiet()
    bus._idle = 239.0
    await seconds(0.5)
    check(bus.active(),"239.5 s are not too long")
    await seconds(1.0)
    check(idle(),"240 s are")
    await quiet_words("Маршрут снят: долго без остановок","the timeout")
