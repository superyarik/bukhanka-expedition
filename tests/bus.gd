extends SceneTree
## The shark bus in the game: how a lap starts, the exchange at a stop, the lines and the messages, skipped stops,
## comfort, the result and its records. The ways out of a lap and the refusals are in tests/bus_exits.gd, which
## reuses the helpers from here.
const Routes = preload("res://bus_routes.gd")
const Run = preload("res://bus_run.gd")
const PATH := "user://logbook-test.cfg"
const SEED := 10 # from `proseka`: 2 get in, then all kinds of stops, one of them without a free seat
const LOOP: Array[String] = ["kordon","proseka","khutor","square","opushka","pond"]
const BOAT := 2 # a trailer
const OPEN := 0.5 # s, the door
const TRIP := 1.1
const STEP := 0.45
var game: Node3D
var car: Vehicle
var bus: Node3D
var failures := 0
var said: Array[String] = [] # all messages since the last `listen()`
var heard := ""
var most := 0 # sharks of the bus shown at once

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame
        most = maxi(most,bus.sharks.visible_count() if bus!=null else 0)
        if game.message.text!=heard:
            heard = game.message.text
            said.append(heard)

func seconds(s: float) -> void:
    await ticks(roundi(s*120.0))

func listen() -> void:
    said.clear()
    heard = game.message.text

func heard_of(words: String) -> Array:
    return said.filter(func(text: String) -> bool: return text.contains(words))

func press(action: String) -> void:
    Input.action_press(action)
    await ticks(2)
    Input.action_release(action)
    await ticks(2)

## Lets every waiting message out, then starts to listen.
func quiet() -> void:
    while not game.notices.is_empty():
        await ticks(1)
    await seconds(game.notices.MESSAGE_TIME+0.05)
    listen()

## Puts the van at a stop: `turn` is added to its yaw, `ahead` moves it along the road.
func place(id: String, turn := 0.0, ahead := 0.0) -> void:
    var stop: Dictionary = Routes.STOPS[id]
    var at: Vector2 = stop.park-Vector2(sin(stop.yaw),cos(stop.yaw))*ahead
    car.global_transform = Transform3D(Basis(Vector3.UP,stop.yaw+turn),Vector3(at.x,game.course.sample(at.x,at.y)+0.41,at.y))
    PhysicsServer3D.body_set_state(car.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,car.global_transform)
    car.linear_velocity = Vector3.ZERO
    car.angular_velocity = Vector3.ZERO

## The same on wheels: a van that is simply moved and then let go gets a huge kick from its suspension.
func roll(id: String, ahead := 0.0) -> void:
    var stop: Dictionary = Routes.STOPS[id]
    var at: Vector2 = stop.park-Vector2(sin(stop.yaw),cos(stop.yaw))*ahead
    game._teleport(spot("lug"),0.0)
    car.freeze = false
    await ticks(1) # the body is let go here, at a stop of another route
    game._teleport(Vector3(at.x,game.course.sample(at.x,at.y)+0.5,at.y),stop.yaw)

## Kicks up and down for a number of frames. Returns whether the sharks were thrown up.
func shake(frames: int) -> bool:
    var bumped := false
    for i in frames:
        car.linear_velocity.y = 1.5 if Engine.get_physics_frames()%8<4 else -1.5
        await ticks(1)
        bumped = bumped or bus.sharks._bump<bus.sharks.BUMP_TIME
    return bumped

## Waits until the door is shut. Returns how long it was open, s.
func exchange() -> float:
    var frames := 0
    while bus.locked() and frames<1200:
        await ticks(1)
        frames += 1
    return frames/120.0

## The van stops at a stop and leaves it when the door is shut.
func serve(id: String) -> void:
    place(id)
    await ticks(3)
    await exchange()
    await ticks(3)

## On the ground at a stop, `up` metres above it.
func spot(id: String, up := 0.5) -> Vector3:
    var at: Vector2 = Routes.STOPS[id].park
    return Vector3(at.x,game.course.sample(at.x,at.y)+up,at.y)

## Puts the boat behind the van and couples it.
func couple() -> void:
    behind()
    game.trailer_rig._connect_hitch(game.trailer_rig.trailers[BOAT])

## `gap` metres between the drawbar and the ball.
func behind(gap := 0.0) -> void:
    var rig: Node3D = game.trailer_rig
    var boat: RigidBody3D = rig.trailers[BOAT]
    var yaw := car.global_rotation.y-PI
    var back: Vector3 = -Vector3(sin(yaw),0.0,cos(yaw))*(rig.LENGTHS[BOAT]+rig.hitch_offset().z+gap)
    boat.global_transform = Transform3D(Basis(Vector3.UP,yaw),car.global_position+back)
    PhysicsServer3D.body_set_state(boat.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,boat.global_transform)

## The boat goes back to its bay.
func unhook() -> void:
    game.trailer_rig.detach()
    if game.trailer_rig.home_free(game.trailer_rig.trailers[BOAT]):
        game.trailer_rig.park_home(game.trailer_rig.trailers[BOAT])

func riders() -> int:
    return bus.sharks.seated().size()

## Nothing of the bus is left: no lap, free pedals, a shut door, nobody in the cabin or on the way.
func idle() -> bool:
    return not bus.active() and not bus.locked() and game.taxi.hinge.rotation.y==0.0 and riders()==0 and not bus.sharks.moving() and bus.status()=="" and bus.target()==null

func pedals_work() -> bool:
    Input.action_press("Throttle")
    await ticks(3)
    var works := car.throttle_input>0.5
    Input.action_release("Throttle")
    await ticks(2)
    return works

## A fresh lap from `at`, with the first exchange over unless `open`.
func lap(at := "proseka", open := false) -> void:
    if bus.active():
        bus.leave()
    place("lug")
    await ticks(3)
    bus.seed = SEED
    place(at)
    await ticks(3)
    if open:
        await seconds(1.2)
    else:
        await exchange()
        await ticks(2)

func start_game() -> bool:
    for old in [PATH,PATH+".tmp"]:
        if FileAccess.file_exists(old):
            DirAccess.remove_absolute(old)
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    if game.get("bus")==null:
        check(false,"the game has a bus")
        quit(1)
        return false
    bus = game.bus
    return true

func _probe() -> void:
    if not start_game():
        return
    await _start_of_game()
    car.freeze = true
    await _sides()
    await _hints()
    await _trailer_at_other_stop()
    await _boarding()
    await _whole_lap()
    await _skipping()
    await _behind()
    await _rearm()
    await _comfort()
    await _records()
    _words_fit()
    await _other_routes()
    await _route_four()
    _budget()
    print("BUS failures=",failures)
    quit(int(failures!=0))

func _start_of_game() -> void:
    await seconds(2.0)
    var gap := Vector2(car.global_position.x,car.global_position.z).distance_to(Routes.STOPS.kordon.park)
    check(idle() and gap>11.0,"the game starts %.1f m from the stop at the cordon, without a lap" % gap)
    var signs := bus.find_children("BusStop*","Node3D",true,false).filter(func(n: Node) -> bool: return n.get_parent().name=="BusStops")
    check(signs.size()==Routes.STOPS.size(),"all stops stand in the world (%d)" % signs.size())
    var off := 0.0
    for one: Node3D in signs:
        off = maxf(off,absf(one.position.y-bus.ground.call(one.position.x,one.position.z)))
    check(off<0.01,"the signs stand on the drawn ground (%.3f)" % off)
    check(bus.find_children("*","CollisionObject3D",true,false).is_empty(),"nothing of the bus collides")
    check(bus.sharks.visible_count()>=1,"sharks wait at the nearest stop before any lap")

func _sides() -> void:
    for sample: Array in [[PI,0.0,"the left side"],[PI*0.5,0.0,"the tail"],[-PI*0.5,0.0,"the nose"],[0.0,5.2,"5 m past the stop"]]:
        place("proseka",sample[0],sample[1])
        await seconds(0.3)
        check(idle() and await pedals_work(),"%s: nothing starts and the pedals are free" % sample[2])
    await roll("proseka")
    car.linear_velocity = -car.global_basis.z*4.0
    await ticks(2)
    check(idle(),"passing by at 4 m/s starts nothing")
    car.freeze = true
    place("lug")
    await seconds(0.3)
    check(idle() and waiting_at("lug")==0 and await pedals_work(),"a stop of another route does nothing")
    check(game.hint.text=="ОСТАНОВКА  ·  здесь маршрут 2, твой — 1","and the hint names its route (%s)" % game.hint.text)

func _hints() -> void:
    place("proseka",0.0,15.0)
    await ticks(4)
    check(game.hint.text=="АВТОБУС 1  ·  правым бортом к остановке","15 m before the stop (%s)" % game.hint.text)
    place("proseka",0.0,22.0)
    await ticks(4)
    check(bus.hud()=="" and not game.hint.text.contains("АВТОБУС"),"22 m away there is no hint (%s)" % game.hint.text)
    place("proseka",PI)
    await ticks(4)
    check(game.hint.text=="АВТОБУС  ·  Поверни правый борт к остановке","the wrong side (%s)" % game.hint.text)
    check(not game.haul_label.visible and bus.target()==null and game.free_map.bus_target==null,"without a lap there is no line and no goal")

## At a stop of another route any line of a trailer comes before the hint of the bus.
func _trailer_at_other_stop() -> void:
    var rig: Node3D = game.trailer_rig
    var words := "ОСТАНОВКА  ·  здесь маршрут 2, твой — 1"
    place("lug")
    await ticks(3)
    check(game.hint.text==words and rig.status(game.touch_ui)=="","no trailer: the hint names the route (%s)" % game.hint.text)
    behind()
    await ticks(3)
    check(rig.attached==null and game.hint.text==("Сцепка готова · Лодка" if game.touch_ui else "P — прицепить · Лодка"),"a loose trailer at the ball: how to couple it (%s)" % game.hint.text)
    behind(2.5)
    await ticks(3)
    check(rig.attached==null and game.hint.text.begins_with("Лодка · Подведи фаркоп") and game.hint.text==rig.status(game.touch_ui),"2.5 m away: the way to its drawbar (%s)" % game.hint.text)
    couple()
    await ticks(3)
    check(rig.attached!=null and game.hint.text==("ПРИЦЕП · Лодка" if game.touch_ui else "P — отцепить · Лодка") and bus.hud()=="","a coupled trailer: its line, none of the bus (%s)" % game.hint.text)
    var boat: RigidBody3D = rig.attached
    var straight := boat.global_basis
    var gear: int = car.current_gear
    boat.global_basis = car.global_basis
    car.current_gear = -1
    game._process(0.0)
    check(rig.reverse_blocked() and game.hint.text.begins_with("Большой угол сцепки"),"a folded one: the warning (%s)" % game.hint.text)
    car.current_gear = gear
    boat.global_basis = straight
    unhook()
    await ticks(3)
    check(game.hint.text==words,"the trailer is gone: the route again (%s)" % game.hint.text)
    # The own stop calls first, with a loose trailer too.
    place("proseka",0.0,15.0)
    behind()
    await ticks(3)
    check(rig.status(game.touch_ui).contains("Лодка") and game.hint.text=="АВТОБУС 1  ·  правым бортом к остановке","a loose trailer at the own stop: the bus first (%s)" % game.hint.text)
    unhook()

func _boarding() -> void:
    var rest: Transform3D = game.plush.transform
    var home: Node = game.plush.get_parent()
    var model := Run.new()
    model.prepare(LOOP.size(),SEED)
    var boarding: int = model.start(1)["in"].size()
    place("lug")
    await quiet()
    bus.seed = SEED
    place("proseka")
    Input.action_press("Throttle")
    await seconds(0.4)
    check(bus.active() and bus.locked() and game.taxi.hinge.rotation.y>0.5,"with the right side to the sign the lap starts and the door opens")
    check(car.throttle_input==0.0 and car.brake_input==1.0,"with the door open the pedals are held")
    check(game.hint.text=="МАРШРУТ 1  ·  Просека  ·  посадка","the hint while the sharks get in (%s)" % game.hint.text)
    await ticks(30)
    Input.action_release("Throttle")
    check(heard=="Маршрут 1 «Западное кольцо»  ·  вези акул по кругу  ·  "+("сойти: ☰ → СОЙТИ" if game.touch_ui else "T — сойти"),"the lap is announced (%s)" % heard)
    check(is_equal_approx(game.taxi.hinge.rotation.y,1.24),"the door is open as wide as for the taxi")
    var took := 0.4+0.25+await exchange()
    check(absf(took-(OPEN*2.0+TRIP+STEP*(boarding-1)))<0.05,"%d sharks take %.2f s" % [boarding,took])
    check(game.taxi.hinge.rotation.y==0.0 and bus.active() and await pedals_work(),"then the door is shut and the pedals are free")
    var inside: Array = game.body_art.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("BusShark"))
    check(boarding>0 and inside.size()==boarding and riders()==boarding and inside.size()<=3,"%d sharks sit in the body" % inside.size())
    check(game.plush.visible and game.plush.get_parent()==home and game.plush.transform.origin.distance_to(rest.origin)<0.4,"the cabin shark is in its place")
    var away := roundi((Routes.STOPS.khutor.park as Vector2).distance_to(Vector2(car.global_position.x,car.global_position.z)))
    check(game.hint.text=="МАРШРУТ 1  →  Западный хутор  ·  %d м" % away,"the way to the next stop (%s)" % game.hint.text)
    var leaving := model.leaving(2)
    var line := "АКУЛЫ %d / 3  ·  КОМФОРТ 100 %%" % boarding+("  ·  выходят %d" % leaving if leaving>0 else "")
    check(game.haul_label.visible and game.haul_label.text==line,"the amber line (%s)" % game.haul_label.text)
    check(bus.target()==Routes.STOPS.khutor.park and game.free_map.bus_target==bus.target() and game.expanded_map.bus_target==bus.target(),"both maps show the next stop")
    var seen := []
    for step in 4: # map, logbook, routes, closed
        await press("full_map")
        seen.append(game.haul_label.visible)
    check(seen==[false,false,false,true],"the map and both pages of the logbook cover the line (%s)" % [seen])
    if game.touch_ui:
        await press("touch_menu")
        check(game.taxi_button.visible and game.taxi_button_label.text=="СОЙТИ","the taxi button leaves the lap (%s)" % game.taxi_button_label.text)
        await press("touch_menu")
    else:
        check(game.camera_help.text.contains("T — сойти с маршрута") and not game.camera_help.text.contains("T — такси"),"the help says what T does (%s)" % game.camera_help.text)
    bus.leave()
    await ticks(3)
    if not game.touch_ui:
        check(game.camera_help.text.contains("T — такси"),"and again after the lap")

## Every stop in order against the rules without a scene, which have the same queues.
func _whole_lap() -> void:
    var model := Run.new()
    model.prepare(LOOP.size(),SEED)
    model.start(1)
    var laps: float = game.logbook.count("bus_laps")
    var sharks: float = game.logbook.count("bus_sharks")
    await lap()
    await quiet()
    var kinds := {}
    for at: int in [2,3,4,5,0]:
        var plan := model.arrive(at)
        var words: String = Routes.STOPS[LOOP[at]].name+"  ·  "
        if plan.out.is_empty() and plan["in"].is_empty():
            words += "мест нет"
            kinds["full"] = true
        else:
            words += "вышло: %d  ·  вошло: %d" % [plan.out.size(),plan["in"].size()]
            kinds["exchange"] = true
        if plan.left>0:
            words += "  ·  не влезло: %d" % plan.left
            kinds["left %s" % plan["in"].is_empty()] = true
        listen()
        place(LOOP[at],0.0,40.0)
        await ticks(2)
        var ribbons: Array = bus.sharks.sharks.filter(func(shark: Node3D) -> bool: return shark.state==bus.Sharks.State.WAITING).map(func(shark: Node3D) -> int: return shark.record.color)
        check(ribbons==bus.run.queues[at].map(func(shark: Dictionary) -> int: return Routes.STOPS[LOOP[shark.to]].color) and not ribbons.is_empty(),"%s: the ribbons name the stops of the sharks (%s)" % [LOOP[at],ribbons])
        place(LOOP[at])
        await ticks(3)
        var moved: int = plan.out.size()+plan["in"].size()
        check(bus.locked()==(moved>0),"%s: %s" % [LOOP[at],"the door opens for %d" % moved if moved>0 else "nobody moves, the door stays shut"])
        var took := await exchange()
        check(moved==0 or absf(took-(OPEN*2.0+TRIP+STEP*(moved-1)))<0.05,"%s: %.2f s" % [LOOP[at],took])
        await ticks(3)
        var aboard := model.seats.filter(func(shark: Variant) -> bool: return shark!=null).size()
        check(riders()==aboard,"%s: %d aboard" % [LOOP[at],riders()])
        await quiet_words(words,LOOP[at])
    check(kinds.size()==4,"the lap has every kind of stop (%s)" % [kinds.keys()])
    var last := model.arrive(1)
    listen()
    place("proseka")
    await seconds(0.3)
    check(bus.locked() and bus.active() and game.hint.text=="МАРШРУТ 1  ·  Просека  ·  конечная" and bus.target()==null,"the last stop (%s)" % game.hint.text)
    check(not game.haul_label.text.contains("выходят"),"nobody is left for a next stop (%s)" % game.haul_label.text)
    await exchange()
    await ticks(3)
    check(last.final and idle(),"after the last stop the lap is over")
    await quiet_words("Круг завершён: маршрут 1  ·  комфорт 100 %%  ·  перевезено: %d  ·  звёзд: 3 из 3  ·  лучший результат" % model.carried,"the result")
    var book: RefCounted = game.logbook
    check(book.record("bus/1/stars")==3.0 and book.record("bus/1/comfort")==100.0,"stars and comfort are in the logbook")
    check(book.count("bus_laps")==laps+1.0 and book.count("bus_sharks")==sharks+model.carried,"and the counters: %d laps, %d sharks" % [book.count("bus_laps"),book.count("bus_sharks")])
    var saved := ConfigFile.new()
    saved.load(PATH)
    check(saved.get_value("records","bus/1/stars",0.0)==3.0 and saved.get_value("stats","bus_laps",0.0)==laps+1.0 and saved.get_value("stats","bus_sharks",0.0)==sharks+model.carried,"all of it is on disk")
    check(not bus.improved,"the game takes the mark of a new record")
    await seconds(1.0)
    check(idle(),"standing at the last stop does not start a new lap")
    await _served_stop("where the lap ended")

## The van stands where a lap was over: no call to a new one and no queue before it has left by more than 11 m.
func _served_stop(label: String) -> void:
    place("proseka",0.0,9.0)
    await ticks(4)
    check(idle() and bus.hud()=="" and not game.hint.text.contains("АВТОБУС"),label+": no invitation 9 m away (%s)" % game.hint.text)
    check(waiting()==0,label+": and no new queue")
    place("proseka",0.0,12.0)
    await ticks(4)
    check(waiting()>0 and game.hint.text=="АВТОБУС 1  ·  правым бортом к остановке",label+": 12 m away the queue is there and the hint calls (%s)" % game.hint.text)

func waiting() -> int:
    return bus.sharks.sharks.filter(func(shark: Node3D) -> bool: return shark.state==bus.Sharks.State.WAITING).size()

## A queue of the own route may be in sight of a stop of another one.
func waiting_at(id: String) -> int:
    var post := Routes.sign_point(Routes.STOPS[id])
    return bus.sharks.sharks.filter(func(shark: Node3D) -> bool: return shark.state==bus.Sharks.State.WAITING and Vector2(shark.global_position.x,shark.global_position.z).distance_to(post)<5.0).size()

func quiet_words(words: String, label: String) -> void:
    await seconds(game.notices.MESSAGE_TIME+0.1)
    check(words in said,"%s: «%s» (%s)" % [label,words,said])

func _skipping() -> void:
    await lap()
    await quiet()
    place("square") # past `khutor`
    await ticks(3)
    await exchange()
    await ticks(3)
    check(bus.status().contains("КОМФОРТ 90 %"),"a skipped stop costs 10 (%s)" % bus.status())
    await quiet_words("Пропущена остановка «Западный хутор»  ·  комфорт −10 %","one skipped stop")
    await quiet()
    place("kordon") # past `opushka` and `pond`
    await ticks(3)
    await exchange()
    await ticks(3)
    check(bus.status().contains("КОМФОРТ 70 %"),"two more cost 20 (%s)" % bus.status())
    await quiet_words("Пропущено остановок: 2  ·  комфорт −20 %","two skipped stops")
    await quiet()
    listen()
    await serve("proseka")
    await seconds(game.notices.MESSAGE_TIME+0.1)
    check(heard_of("комфорт 70 %").size()==1 and heard_of("звёзд: 1 из 3").size()==1 and heard_of("лучший").is_empty(),"three skipped stops leave one star and no best result (%s)" % [said])
    check(game.logbook.record("bus/1/comfort")==100.0 and game.logbook.record("bus/1/stars")==3.0,"the better records stay")

func _behind() -> void:
    await lap()
    await serve("khutor")
    await serve("square")
    place("khutor")
    await seconds(0.3)
    check(bus.active() and not bus.locked() and await pedals_work(),"a stop behind does nothing")
    check(game.hint.text=="МАРШРУТ 1  ·  эта остановка уже позади","and the hint says so (%s)" % game.hint.text)
    place("opushka",PI)
    await seconds(0.3)
    check(not bus.locked() and game.hint.text=="АВТОБУС  ·  Поверни правый борт к остановке","the left side during a lap (%s)" % game.hint.text)
    bus.leave()

## The start is also the end of the lap, but only after another stop: whoever rolls back to it has not driven a lap.
func _rearm() -> void:
    await lap()
    await seconds(1.0)
    check(bus.active() and not bus.locked(),"standing on at the start does not end the lap")
    place("proseka",0.0,8.0)
    await ticks(4)
    place("proseka")
    await seconds(0.3)
    check(bus.active() and not bus.locked(),"8 m away and back: the start is not the end yet")
    # Real driving this time.
    await roll("proseka")
    await seconds(1.0)
    check(bus.active() and not bus.locked(),"nor does a jump to where it stands")
    Input.action_press("Throttle")
    var gone := 0.0
    for i in 1200:
        await ticks(1)
        gone = Vector2(car.global_position.x,car.global_position.z).distance_to(Routes.STOPS.proseka.park)
        if gone>13.0:
            break
    Input.action_release("Throttle")
    check(gone>13.0 and gone<14.0 and bus.active() and not bus.locked(),"the van drives off (%.1f m)" % gone)
    car.freeze = true
    place("proseka")
    await seconds(0.3)
    check(bus.active() and not bus.locked(),"13 m away and back: still not the end")
    bus.leave()
    # Three times, as a player would who looks for a cheap star.
    var book: RefCounted = game.logbook
    var laps: float = book.count("bus_laps")
    var sharks: float = book.count("bus_sharks")
    for record: String in ["bus/1/stars","bus/1/comfort"]:
        book._cfg.set_value("records",record,0.0)
    await lap()
    await quiet()
    for i in 3:
        place("proseka",0.0,13.0)
        await ticks(4)
        place("proseka",PI)
        await ticks(4)
        check(game.hint.text.begins_with("МАРШРУТ 1  →  Западный хутор"),"round %d: with the left side nothing asks to turn there (%s)" % [i+1,game.hint.text])
        place("proseka")
        await seconds(1.0)
        check(bus.active() and not bus.locked() and bus.run.next==1 and bus.status().contains("КОМФОРТ 100 %"),"round %d: the lap goes on, nothing is skipped (%s)" % [i+1,bus.status()])
        check(game.hint.text.begins_with("МАРШРУТ 1  →  Западный хутор") and await pedals_work(),"round %d: the hint leads to the next stop, the pedals are free (%s)" % [i+1,game.hint.text])
    await seconds(3.0)
    check(said.is_empty(),"without a word (%s)" % [said])
    check(book.count("bus_laps")==laps and book.count("bus_sharks")==sharks and book.record("bus/1/stars")==0.0 and book.record("bus/1/comfort")==0.0,"no lap, no sharks and no record in the logbook")
    bus.run.queues[1].append({"to":2,"size":0.65}) # one that nobody takes along
    await serve("khutor")
    var carried: float = book.count("bus_sharks")
    place("proseka")
    await ticks(4)
    check(bus.locked() and game.hint.text.contains("конечная"),"after one other stop the start is the end of the lap")
    var left: Array = bus.sharks.sharks.filter(func(shark: Node3D) -> bool: return shark.state==bus.Sharks.State.STANDING and shark.place>=0)
    check(waiting()==0 and left.size()==1 and left[0].visible,"the one that was left there does not vanish at once")
    await seconds(0.5)
    check(left.size()==1 and not left[0].visible,"it shrinks")
    await exchange()
    await ticks(2)
    check(idle() and waiting()==0,"when the door shuts no new queue pops up in front of the player")
    await seconds(8.0)
    check("Пропущено остановок: 4  ·  комфорт −40 %" in said and heard_of("Круг завершён: маршрут 1  ·  комфорт 60 %").size()==1,"the four skipped stops count (%s)" % [said])
    check(book.count("bus_laps")==laps+1.0 and book.count("bus_sharks")>=carried and book.record("bus/1/stars")==1.0,"and the lap is in the logbook")
    # The place of the recovery may be the start itself, when the lap has just begun.
    await lap()
    place("proseka",0.0,14.0)
    await ticks(4)
    game.last_safe = spot("proseka")
    game.last_safe_yaw = Routes.STOPS.proseka.yaw
    game._recover()
    await seconds(0.5)
    check(bus.active() and not bus.locked(),"a recovery back to the start does not end the lap")
    bus.leave()

func _comfort() -> void:
    await lap()
    var care: RefCounted = bus.care
    check(care.integrity==100.0 and riders()>0,"the exchange itself costs nothing")
    await roll("proseka",30.0)
    await seconds(2.0)
    check(care.integrity==100.0 and bus.active(),"the jump and the drop cost nothing (%.2f)" % care.integrity)
    var bumped := await shake(40)
    var left: float = care.integrity
    check(left<98.0 and left>0.0 and bumped,"jolts cost comfort and throw the sharks up (%.1f)" % left)
    check(game.haul_label.text.contains("КОМФОРТ %d %%" % floori(left)),"the line rounds down (%s)" % game.haul_label.text)
    # Not while the door is open, and not for 0.5 s after it. The calm after the jump is shorter than that.
    care.integrity = 100.0
    await roll("khutor")
    for i in 60:
        await ticks(1)
        if bus.locked():
            break
    var frames := 0
    while bus.locked() and frames<1200:
        await shake(1)
        frames += 1
    await shake(48)
    check(frames/120.0>care.SETTLE and care.integrity==100.0,"%.1f s with the door open and 0.4 s after nothing counts (%.2f)" % [frames/120.0,care.integrity])
    await shake(40)
    left = care.integrity
    check(left<100.0,"then it counts again (%.1f)" % left)
    # Lying on the side.
    car.freeze = true
    place("opushka",0.0,40.0)
    await seconds(1.0)
    care.integrity = 100.0
    car.global_basis = car.global_basis.rotated(car.global_basis.z,PI*0.5)
    var aboard := riders()
    await seconds(1.0)
    check(absf(care.integrity-75.0)<1.0 and bus.active() and riders()==aboard and aboard>0,"lying on the side costs 25 a second, the sharks stay (%.1f)" % care.integrity)
    left = care.integrity
    # Nobody aboard: nobody to shake.
    await roll("opushka",40.0)
    await seconds(2.0)
    bus.sharks.clear_riders()
    bus.run.seats.fill(null)
    await shake(60)
    check(care.integrity==left and bus.active(),"an empty bus loses nothing (%.2f, %.2f)" % [left,care.integrity])
    car.freeze = true
    bus.leave()

func _records() -> void:
    # A comfort of 89.6 is not yet 90.
    game.logbook._cfg.set_value("records","bus/1/comfort",50.0)
    await lap()
    await quiet()
    for id: String in ["khutor","square","opushka","pond","kordon"]:
        await serve(id)
    bus.care.integrity = 89.6
    await quiet()
    await serve("proseka")
    await seconds(game.notices.MESSAGE_TIME+0.1)
    check(heard_of("комфорт 89 %").size()==1 and heard_of("звёзд: 2 из 3  ·  лучший результат").size()==1,"89.6 is shown as 89 and gives two stars (%s)" % [said])
    check(game.logbook.record("bus/1/comfort")==89.0,"whole per cent in the logbook")
    # Nobody waits anywhere.
    var laps: float = game.logbook.count("bus_laps")
    place("lug")
    await ticks(3)
    bus.seed = SEED
    for queue: Array in bus.run.queues:
        queue.clear()
    await quiet()
    place("proseka")
    await ticks(4)
    check(bus.active() and not bus.locked(),"an empty first stop starts the lap with the door shut")
    place("khutor")
    await ticks(4)
    place("proseka")
    await ticks(4)
    await seconds(game.notices.MESSAGE_TIME*4.0)
    check(idle() and "Круг без пассажиров не в зачёт" in said and game.logbook.count("bus_laps")==laps,"a lap without passengers does not count (%s)" % [said])

func width(label: Label, text: String, size: int) -> float:
    return label.get_theme_font("font").get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x

## Risk 11 of the design.
func _words_fit() -> void:
    var longest := "МАРШРУТ 3  →  Поворот на полигон  ·  1240 м"
    var size: int = game.HINT_FONT
    while size>10 and width(game.hint,longest,size)>game.BUS_HINT_WIDTH:
        size -= 1
    check(width(game.hint,longest,size)<=game.BUS_HINT_WIDTH,"the longest hint fits at size %d (%.0f of %.0f px)" % [size,width(game.hint,longest,size),game.BUS_HINT_WIDTH])
    var stars := "Круг завершён: маршрут 1  ·  комфорт 100 %  ·  перевезено: 12  ·  звёзд: 3 из 3"
    var room: float = game.MENU_BUTTON.position.x-8.0-game.message.position.x
    check(width(game.message,stars+"…",16)<=room,"the stars of the result stay left of the menu button (%.0f of %.0f px)" % [width(game.message,stars+"…",16),room])

## Takes the van `trim` in the garage of the northern village, as the player does.
func take(trim: int) -> void:
    var frozen := car.freeze
    var at: Vector2 = game.garage.approach(game.garage.slots.find(trim))
    game._teleport(spot("lug"),0.0)
    car.freeze = false
    await ticks(3) # let go here, see roll()
    game._teleport(Vector3(at.x,game.course.sample(at.x,at.y)+0.62,at.y),PI)
    await seconds(0.6)
    await press("garage_swap")
    check(game.garage.active_id==trim and bus.route==Routes.VAN_ROUTE[trim],"%s drives the route %d" % [game.garage.TRIM_NAMES[trim],bus.route])
    car.freeze = frozen

## Each van serves the stops of its own route only, and sharks wait nowhere else.
func _other_routes() -> void:
    check(eased(1.0),"route 1 is judged by the common profile (%s)" % [gains()])
    for trim: int in [1,2,3,0]:
        await take(trim)
        var number: int = Routes.VAN_ROUTE[trim]
        var wrong := []
        for id: String in Routes.STOPS:
            var own: bool = number in Routes.routes_of(id)
            place(id,0.0,15.0)
            await ticks(3)
            if (waiting_at(id)>0)!=own or bus.active():
                wrong.append(id)
        check(wrong.is_empty(),"route %d: sharks wait at its stops only %s" % [number,wrong])
    await take(1)
    place("proseka")
    await seconds(0.3)
    check(idle() and await pedals_work(),"the grey van at a stop of the route 1: no lap starts, the pedals are free")
    check(game.hint.text=="ОСТАНОВКА  ·  здесь маршрут 1, твой — 2","the hint names the route (%s)" % game.hint.text)
    place("proseka",PI)
    await seconds(0.3)
    check(idle() and game.hint.text=="ОСТАНОВКА  ·  здесь маршрут 1, твой — 2","with the left side too (%s)" % game.hint.text)
    place("proseka",0.0,19.0)
    await ticks(3)
    check(game.hint.text=="ОСТАНОВКА  ·  здесь маршрут 1, твой — 2","19 m away (%s)" % game.hint.text)
    place("proseka",0.0,21.0)
    await ticks(3)
    check(bus.hud()=="" and not game.hint.text.contains("ОСТАНОВКА"),"21 m away there is no hint (%s)" % game.hint.text)
    place("opushka",0.0,15.0)
    await ticks(3)
    check(game.hint.text=="АВТОБУС 2  ·  правым бортом к остановке","the shared stop calls the grey van (%s)" % game.hint.text)
    place("opushka")
    await ticks(3)
    await exchange()
    check(bus.active() and bus.run.next==1 and bus.target()==Routes.STOPS.lug.park,"and starts a lap of the route 2")
    check(eased(0.4),"which forgives its broken road: 0.4 of the gains, the same thresholds (%s)" % [gains()])
    bus.care.integrity = 100.0
    bus.rescued()
    check(bus.care.integrity==85.0,"but a recovery costs 15 there too (%.1f)" % bus.care.integrity)
    place("proseka")
    await seconds(0.3)
    check(not bus.locked() and game.hint.text.begins_with("МАРШРУТ 2  →  Луг"),"during a lap a stop of another route says nothing (%s)" % game.hint.text)
    bus.leave()
    await take(0)
    place("lug")
    await ticks(3)
    place("proseka")
    await ticks(3)
    check(bus.active() and bus.route==1 and eased(1.0),"after a swap back to the route 1 the common profile is back (%s)" % [gains()])
    bus.leave()
    await take(2)
    place("opushka")
    await seconds(0.3)
    var words := "ОСТАНОВКА  ·  здесь маршруты 1 и 2, твой — 3"
    check(idle() and game.hint.text==words,"two routes at one stop (%s)" % game.hint.text)
    var size: int = game.hint.get_theme_font_size("font_size")
    var right: float = game.hint.position.x+width(game.hint,words,size)
    check(size>=10 and right<=game.hint.get_parent().size.x-game.hint.position.x,"the hint stays inside its panel at size %d (%.0f of %.0f px)" % [size,right,game.hint.get_parent().size.x])

func gains() -> Array:
    return [bus.care.a0,bus.care.gain,bus.care.a0_flat,bus.care.gain_flat]

## The profile of the lap: the gains of COMFORT by `factor`, its thresholds as they are.
func eased(factor: float) -> bool:
    var c: Dictionary = bus.COMFORT
    var wanted := [c.a0,c.gain*factor,c.a0_flat,c.gain_flat*factor]
    for i in 4:
        if not is_equal_approx(gains()[i],wanted[i]):
            return false
    return true

## A lap of the shortest route: its number and title in the messages, its own records.
func _route_four() -> void:
    await take(3)
    var before: float = game.logbook.record("bus/1/comfort")
    await quiet()
    await lap("fork")
    await seconds(0.3)
    check(heard.begins_with("Маршрут 4 «Через брод»  ·  вези акул по кругу"),"the lap is announced (%s)" % heard)
    check(game.hint.text.begins_with("МАРШРУТ 4  →  Южный берег"),"the way to the next stop (%s)" % game.hint.text)
    await serve("southbank")
    await serve("northbank")
    await quiet()
    await serve("fork")
    await seconds(game.notices.MESSAGE_TIME+0.1)
    check(heard_of("Круг завершён: маршрут 4  ·  комфорт 100 %").size()==1,"the result names the route (%s)" % [said])
    check(game.logbook.record("bus/4/stars")==3.0 and game.logbook.record("bus/4/comfort")==100.0 and game.logbook.record("bus/1/comfort")==before,"the records are those of the route 4")

func _budget() -> void:
    check(most<=10,"at most 10 sharks at once (%d)" % most)
    check(bus.sharks.triangles()<=2000,"%d triangles each" % bus.sharks.triangles())
    var shadows: int = bus.sharks.find_children("*","GeometryInstance3D",true,false).filter(func(g: GeometryInstance3D) -> bool: return g.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF).size()
    check(shadows==0,"they cast no shadows")
