extends SceneTree
## Site trials in the game: clay climb attempts, drift scores, the trailer bay, the streak in the cardboard town, records
## in the logbook, and the cases that must not count.
const ClayClimb = preload("res://clay_climb.gd")
const BayTrial = preload("res://bay_trial.gd")
const CardboardStreak = preload("res://cardboard_streak.gd")
const DriftScore = preload("res://drift_score.gd")
const ClayTrial = preload("res://clay_trial.gd")
const TrailerLayout = preload("res://trailer_layout.gd")
const CardboardTown = preload("res://cardboard_town.gd")
const PATH := "user://logbook-test.cfg"
const START_Z := 535.0
const PAD := Vector2(290.0,170.0) # start on the drift pad
## All twelve houses in one drive: along the north side, down the west one, back through the south and east.
const TOWN_ROUTE: Array[String] = ["Boxes","Kiosk","Depot","Workshop","HouseWest","Barn","Lookout","TicketStand","MiniMart","HouseEast","Cinema","StarterHouse"]
var game: Node3D
var car: Vehicle
var failures := 0
var said: Array[String] = [] # messages of the trials since the last `listen()`
var heard := ""

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame
        _listen_now()

func listen() -> void:
    said.clear()
    heard = game.message.text

func _listen_now() -> void:
    if game.message.text!=heard:
        heard = game.message.text
        if heard.begins_with("Глина") or heard.begins_with("Занос") or heard.contains("в боксе") or heard.begins_with("Картон:"):
            said.append(heard)

func metres(mode: int) -> float:
    return game.logbook.record("clay/%d" % mode)

func release() -> void:
    for action in ["Throttle","Steer Left","Steer Right","Brakes"]:
        Input.action_release(action)

## Waits until the next message can come out at once.
func quiet() -> void:
    await ticks(roundi(game.notices.MESSAGE_TIME*120.0)+5)

func press(action: String) -> void:
    Input.action_press(action)
    await ticks(2)
    Input.action_release(action)

## Stands at the bottom of the ruts, nose uphill, until the car settles.
func park() -> void:
    release()
    await quiet()
    game._teleport(Vector3(ClayClimb.X,game.course.sample(ClayClimb.X,START_Z)+0.65,START_Z),PI)
    game.message.text = ""
    listen()
    Input.action_press("Brakes")
    await ticks(75)
    Input.action_release("Brakes")

## The driver of tests/traction.gd: full throttle and a light line correction. Stops at a result.
## Returns the largest distance from the axis of the ruts.
func climb(seconds: float, until_z := INF) -> float:
    var widest := 0.0
    var results := said.size()
    Input.action_press("Throttle")
    for i in roundi(seconds*120.0):
        await ticks(1)
        widest = maxf(widest,absf(car.position.x-ClayClimb.X))
        if said.size()>results or car.position.z>=until_z:
            break
        var forward := -car.global_basis.z
        var target := atan2((ClayClimb.X-car.position.x)*0.45,1.0)
        var adjust := wrapf(target-atan2(forward.x,forward.z),-PI,PI)
        Input.action_release("Steer Left")
        Input.action_release("Steer Right")
        if absf(adjust)>0.035:
            Input.action_press("Steer Left" if adjust>0.0 else "Steer Right",clampf(absf(adjust)*1.6,0.0,0.70))
    release()
    print("CLIMB mode ",game.mode," z ",car.position.z," widest ",widest," said ",said)
    return widest

func result() -> String:
    return said[-1] if not said.is_empty() else ""

func _probe() -> void:
    for old in [PATH,PATH+".tmp"]:
        if FileAccess.file_exists(old):
            DirAccess.remove_absolute(old)
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    await ticks(40)
    if game.get("trials")==null:
        check(false,"the game has site trials")
        quit(1)
        return
    check(game.trials.section()["of"]==12 and game.trials.total_stars()==0,"a new logbook has 0 of 12 stars")
    check(game.trials.section()["rows"][0]==["Глина, м  ·  2H —  ·  4H —  ·  4L —  ·  БЛОК —",0],"the row of a new logbook (%s)" % [game.trials.section()["rows"]])
    _queue()
    await _late_prompt()
    await _records()
    await _metres()
    await _stroll()
    await _interrupted()
    await _not_eligible()
    await _drift()
    await _two_results()
    await _bay()
    await _streak()
    await _full_streak()
    await _other_modes()
    await _restart()
    _journal()
    print("SITE TRIALS failures=",failures)
    quit(int(failures!=0))

## A coordinator outside the game with its own queue. In the air it reads nothing from the car.
func _queue() -> void:
    var trials: Node = load("res://site_trials.gd").new()
    var queue: RefCounted = load("res://notice_queue.gd").new()
    trials.town = game.cardboard_town
    trials.notices = queue
    queue._messages.append_array(["первое","второе"])
    var out := []
    for i in 720:
        trials.step(1.0/120.0,1,true,true)
        var words: String = queue.step(1.0/120.0)
        if not words.is_empty():
            out.append([i,words])
    check(out.size()==2 and out[0]==[0,"первое"] and out[1][1]=="второе" and absi(out[1][0]-300)<=1,"two messages of one frame come out 2.5 s apart, in order (%s)" % [out])
    trials._clay_prompt = "старт"
    queue._messages.append_array(["итог","старт"])
    trials.cancel()
    check(queue._messages==(["итог"] as Array[String]),"a cancelled attempt takes back its waiting prompt, not a result (%s)" % [queue._messages])
    queue._hold = 1.0
    trials._say("занос")
    trials.step(1.0/120.0,1,false,false)
    check(queue._messages==(["итог"] as Array[String]),"a timed run, practice or a taxi ride takes back only what the trials said (%s)" % [queue._messages])
    queue.clear()
    for i in 240:
        trials.slide.step(1.0/120.0,10.0,30.0,true)
    trials.step(1.0/120.0,1,true,true)
    check(not trials.slide.sliding and trials.slide.current==0.0 and queue._messages.is_empty(),"a take-off ends a slide without a result")
    trials.free()

## The call to start waits behind an earlier message; the climb begins before its turn comes.
func _late_prompt() -> void:
    game.set_mode(2,false)
    await quiet()
    game.notices._hold = 60.0
    await park()
    # The drop after `_teleport` counts as a start; the trial arms again 2 s later.
    Input.action_press("Brakes")
    await ticks(360)
    release()
    check(game.notices._messages==(["Глина · старт с места в 4L · газ!"] as Array[String]),"the prompt waits for its turn (%s)" % [game.notices._messages])
    await climb(13.0,540.0)
    game.notices._hold = 0.0
    await ticks(5)
    check(said.is_empty() and game.notices._messages.is_empty(),"no call to start in the middle of the climb (%s)" % [said])
    # The same prompt, but the van creeps backwards out of the start.
    await quiet()
    game.notices._hold = 60.0
    await park()
    Input.action_press("Brakes")
    await ticks(360)
    release()
    var waiting: int = game.notices._messages.size()
    var armed := true
    for i in 1800:
        if car.position.z<528.9:
            break
        armed = armed and (game.trials.clay.armed() or car.position.z<529.1)
        car.linear_velocity = car.global_basis.z*0.6
        await ticks(1)
    game.notices._hold = 0.0
    await ticks(5)
    check(waiting==1 and armed and car.position.z<529.0 and said.is_empty() and game.notices._messages.is_empty(),"no call to start after the van crept away (z %.1f, armed %s, %s)" % [car.position.z,armed,said])

func _records() -> void:
    game.set_mode(2,false)
    await park()
    check("Глина · старт с места в 4L · газ!" in said,"stopping at the start arms the climb (%s)" % [said])
    var widest := await climb(13.0)
    check(result()=="Глина · 4L: вершина!  ·  лучший результат  ·  звёзд: 2 из 3","4L takes the top (%s, %.2f m off the axis)" % [result(),widest])
    check(metres(2)==32.0,"the top is 32 m in the logbook (%.2f)" % metres(2))
    check(not game.trials.improved,"the game takes the mark of a new record")
    var saved := ConfigFile.new()
    saved.load(PATH)
    check(saved.get_value("records","clay/2",0.0)==32.0,"the record is on disk at once")

    await park()
    await climb(13.0)
    check(result()=="Глина · 4L: вершина!","the same result again is not a record (%s)" % result())

    game.set_mode(0,false)
    await park()
    await climb(20.0)
    # Held at full throttle 2H creeps at 0.5 m/s and never stands; here the driver gives up after 20 s.
    if not result().contains("лучший"):
        Input.action_press("Brakes")
        await ticks(360)
        release()
    check(metres(0)>0.0 and result()==("Глина · 2H: вершина!" if metres(0)==32.0 else "Глина · 2H: %d м" % int(metres(0)))+"  ·  лучший результат","2H has its own record (%s, %.2f m)" % [result(),metres(0)])
    check(game.trials.total_stars()>=2,"the top gives two stars (%d)" % game.trials.total_stars())

## Whole metres are stored, as shown; stars are named only when there are more of them.
func _metres() -> void:
    var book: RefCounted = game.logbook
    var kept: Array = range(4).map(func(mode: int) -> float: return metres(mode))
    for mode in 4:
        book._cfg.set_value("records","clay/%d" % mode,0.0)
    await finish_climb(1,14.2)
    check(result()=="Глина · 4H: 14 м  ·  лучший результат  ·  звёзд: 1 из 3" and metres(1)==14.0,"the first attempt names its star (%s, %.2f)" % [said,metres(1)])
    await finish_climb(1,14.6)
    check(result()=="Глина · 4H: 14 м" and metres(1)==14.0,"14.6 m after 14.2 m is not a record (%s, %.2f)" % [said,metres(1)])
    await finish_climb(1,15.0)
    check(result()=="Глина · 4H: 15 м  ·  лучший результат","a record without a new star (%s)" % [said])
    for mode in 4:
        book._cfg.set_value("records","clay/%d" % mode,kept[mode])

## Ends an attempt with this result: the van is suddenly beside the ruts.
func finish_climb(mode: int, reached: float) -> void:
    await quiet()
    place(Vector2(ClayClimb.X+5.0,540.0),PI)
    listen()
    game.trials.clay._state = ClayTrial.State.CLIMBING
    game.trials.clay._mode = mode
    game.trials.clay._farthest = reached
    game.set_mode(mode,false)
    game.message.text = ""
    listen()
    await ticks(3)

## «Прогулка» changes to the low range by itself when the van stands under gas; a wall makes it stand.
func _stroll() -> void:
    game._set_assist(DrivingAssist.STROLL)
    game.set_mode(1,false)
    await park()
    var wall := _wall(550.0)
    Input.action_press("Throttle")
    for i in 1200:
        await ticks(1)
        if game.mode>=2:
            break
    wall.free()
    check(game.mode==2 and game.assist.restore_mode==1,"the game engaged the low range during the attempt (mode %d)" % game.mode)
    await climb(20.0)
    check(result()=="Глина · 4L: вершина!" and metres(1)==0.0,"the helped climb counts for 4L, not for 4H (%s, %.2f m)" % [result(),metres(1)])
    game._set_assist(DrivingAssist.EXPEDITION)

func _wall(z: float) -> StaticBody3D:
    var wall := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(8.0,6.0,1.0)
    shape.shape = box
    wall.add_child(shape)
    wall.position = Vector3(ClayClimb.X,game.course.sample(ClayClimb.X,z)+1.0,z)
    game.add_child(wall)
    return wall

func _interrupted() -> void:
    game.set_mode(3,false)
    await park()
    await climb(13.0,545.0)
    check(car.position.z>=545.0 and result().begins_with("Глина · старт"),"the attempt is under way (%s)" % result())
    # Recovery in the ruts above the start: standing there must not end the old attempt.
    game.last_safe = Vector3(ClayClimb.X,game.course.sample(ClayClimb.X,542.0)+0.65,542.0)
    game.last_safe_yaw = PI
    game.message.text = ""
    listen()
    Input.action_press("Brakes")
    Input.action_press("reset_car")
    await ticks(2)
    Input.action_release("reset_car")
    await ticks(360)
    release()
    check(absf(car.position.z-542.0)<1.0 and said.is_empty() and metres(3)==0.0,"recovery ends the attempt without a result (%s, %.2f m)" % [said,metres(3)])
    await park()
    await climb(13.0,545.0)
    var climbing: bool = game.trials.clay._state==ClayTrial.State.CLIMBING
    listen()
    await press("toggle_flight")
    check(climbing and game.flight.active and game.trials.clay._state==ClayTrial.State.IDLE,"a take-off ends the attempt")
    await ticks(360)
    check(game.flight.active and said.is_empty() and metres(3)==0.0,"without a message and without a record (%s, %.2f m)" % [said,metres(3)])

func _not_eligible() -> void:
    game._set_eight_variant(0)
    await park()
    await ticks(60)
    check(car.position.z>531.0 and car.position.z<538.0 and said.is_empty(),"the 8x8 does not take part (%s)" % [said])
    game._set_eight_variant(-1)
    check(await _arms_at_start(),"the ordinary van arms at once")
    game._new_run()
    check(not await _arms_at_start() and not game.free_mode,"a timed run does not start the trial (%s)" % [said])
    game._open_world()

## A timed run sends a van this far from the route back at once, so it is put on the start again and again.
func _arms_at_start() -> bool:
    await quiet()
    game.message.text = ""
    listen()
    for i in 30:
        game._teleport(Vector3(ClayClimb.X,game.course.sample(ClayClimb.X,START_Z)+0.65,START_Z),PI)
        await ticks(1)
    return not said.is_empty()

## The driver of tests/easy_drift.gd: full gas and one steering key, here for 9 s. Returns the most points
## that one slide had; the hint line of that time goes to `hints`.
func arc(at: Vector2, entry_speed: float, hints: Array[String]) -> float:
    await enter_arc(at,entry_speed)
    var most := 0.0
    for i in 9*120:
        await ticks(1)
        most = maxf(most,game.trials.slide.current)
        if game.trials.slide.sliding:
            hints.append(game.trials.hud())
    release()
    await ticks(180)
    print("ARC mode ",game.mode," entry ",entry_speed," points ",most," at ",car.position," said ",said)
    return most

func enter_arc(at: Vector2, entry_speed: float) -> void:
    release()
    game.set_mode(1,false)
    await quiet()
    game._teleport(Vector3(at.x,game.course.sample(at.x,at.y)+0.62,at.y),PI)
    await ticks(120)
    listen()
    car.linear_velocity = Vector3(0,0,entry_speed)
    Input.action_press("Throttle")
    Input.action_press("Steer Left")

func _drift() -> void:
    var book: RefCounted = game.logbook
    var hints: Array[String] = []
    var easy := await arc(PAD,8.0,hints)
    check(book.record("drift/best")>=DriftScore.STARS[0],"a simple slide earns a star (%.0f)" % book.record("drift/best"))
    check(not hints.is_empty() and hints.all(func(words: String) -> bool: return words.begins_with("ЗАНОС  ")),"the hint line shows the points (%s)" % [hints.slice(-1)])
    check(said.size()==1 and said[0]=="Занос: %d  ·  рекорд %d  ·  звёзд: %d из 3" % [int(easy),int(easy),DriftScore.stars(easy)],"the result is announced (%s)" % [said])
    check(game.trials.hud()=="" and not game.trials.improved,"the hint is gone, the game took the mark of the record")
    var fast := await arc(PAD,14.0,hints)
    print("CALIBRATION S_easy ",easy," S_fast ",fast)
    check(DriftScore.stars(maxf(easy,fast))==3,"three stars are in reach (%.0f, %.0f)" % [easy,fast])
    check(hints.any(func(words: String) -> bool: return words.ends_with("  ·  выровняй машину")),"after 8 s the hint asks to straighten")
    var best: float = book.record("drift/best")
    check(best==floorf(maxf(easy,fast)),"the logbook keeps the best slide (%.0f)" % best)
    book._cfg.set_value("records","drift/best",1.0)
    hints.clear()
    var road: Vector3 = game.course.point_at(0.0)
    var outside := await arc(Vector2(road.x,road.z),14.0,hints)
    check(outside==0.0 and hints.is_empty() and said.is_empty() and book.record("drift/best")==1.0,"the same on the road by the cordon gives nothing (%.0f)" % outside)
    await enter_arc(PAD,14.0)
    for i in 9*120:
        await ticks(1)
        if game.trials.slide.current>=200.0:
            break
    var points: float = game.trials.slide.current
    release()
    Input.action_press("reset_car")
    await ticks(2)
    Input.action_release("reset_car")
    await ticks(360)
    check(points>=200.0 and said.is_empty() and not game.trials.slide.sliding and book.record("drift/best")==1.0,"recovery ends a slide of %.0f points without a result (%s)" % [points,said])
    book._cfg.set_value("records","drift/best",best)

## A slide that ends while the clay climb ends: both results are shown for their time.
func _two_results() -> void:
    game.set_mode(2,false)
    await park()
    await climb(13.0,569.0)
    listen()
    for i in 240:
        game.trials.slide.step(1.0/120.0,10.0,30.0,true)
    var at: Array[int] = []
    for i in 600:
        await ticks(1)
        if said.size()>at.size():
            at.append(i)
    check(said.size()==2 and said[0].begins_with("Глина · 4L: вершина!") and said[1].begins_with("Занос: 200"),"both results come out in order (%s)" % [said])
    check(at.size()==2 and absi(at[1]-at[0]-300)<=2,"the second one waits 2.5 s (%s frames)" % [at])

## Puts trailer `kind` with its axle at `at`, turned by `yaw_deg` from «drawbar to the exit», the van in
## front of it, nose to the exit, and couples them.
func dock(kind: int, at: Vector2, yaw_deg := 0.0) -> void:
    release()
    await quiet()
    var rig: Node3D = game.trailer_rig
    var trailer: RigidBody3D = rig.trailers[kind]
    var yaw := PI+deg_to_rad(yaw_deg)
    var tongue: Vector2 = at+Vector2(sin(yaw),cos(yaw))*rig.LENGTHS[kind]
    var van: Vector2 = tongue-Vector2(0.0,rig.hitch_offset().z)
    game._teleport(Vector3(van.x,game.course.sample(van.x,van.y)+0.65,van.y),0.0)
    trailer.global_transform = Transform3D(Basis(Vector3.UP,yaw),Vector3(at.x,game.course.sample(at.x,at.y)+rig.PARK_HEIGHT,at.y))
    PhysicsServer3D.body_set_state(trailer.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,trailer.global_transform)
    Input.action_press("Brakes")
    await ticks(90)
    game.message.text = ""
    listen()
    rig._connect_hitch(trailer)

## The text of the hint line ends left of the speed panel.
func hint_fits() -> bool:
    var line: Label = game.hint
    var width := line.get_theme_font("font").get_string_size(line.text,HORIZONTAL_ALIGNMENT_LEFT,-1,line.get_theme_font_size("font_size")).x
    var panel: Control = game.speed_display.get_parent()
    return line.global_position.x+width<panel.global_position.x

func _bay() -> void:
    const BAY := Vector2(214.0,400.0)
    var book: RefCounted = game.logbook
    # The first coupling starts the haul of the boat, and the game says so before anything else.
    await dock(2,Vector2(BAY.x,370.0))
    await ticks(30)
    await dock(2,BAY)
    await ticks(180)
    check(book.record("bay/2")==3.0 and said==(["Лодка в боксе  ·  звёзд: 3 из 3"] as Array[String]),"the boat stands straight in the bay (%s, %.0f)" % [said,book.record("bay/2")])
    check(game.trials.section()["rows"][2]==["Задний ход с прицепом  ·  прицепов 1 / 4",3],"the bay row counts the trailer (%s)" % [game.trials.section()["rows"][2]])
    await dock(2,BAY,10.0)
    await ticks(180)
    check(said.is_empty(),"without a way out there is no second result (%s)" % [said])
    check(game.hint.text=="БОКС  ·  для новой попытки выедь метров на пять за конусы","but the hint line tells how to get one (%s)" % game.hint.text)
    check(hint_fits(),"the longest bay hint does not run under the speed panel")
    await dock(2,Vector2(BAY.x,370.0))
    await ticks(30)
    check(game.hint.text.contains("Лодка"),"outside the bay the hint line shows the trailer (%s)" % game.hint.text)
    check(game.hint.get_theme_font_size("font_size")==game.HINT_FONT,"in its usual size (%d)" % game.hint.get_theme_font_size("font_size"))
    await dock(2,BAY,16.0)
    await ticks(180)
    var drawbar: Vector3 = game.trailer_rig.attached.global_basis.z
    var yaw := absf(rad_to_deg(Vector2(drawbar.x,drawbar.z).angle_to(Vector2(0.0,-1.0))))
    check(said.is_empty() and yaw>12.0 and game.hint.text=="БОКС  ·  прицеп под углом %d°, нужно до 12°" % ceili(yaw),"crooked in the bay: the hint line tells why (%.1f, %s, %s)" % [yaw,game.hint.text,said])
    game.trials.step(1.0/120.0,game.mode,false,false)
    check(game.trials.bay_hint()=="","no bay hint outside free roam")
    await dock(2,BAY,75.0)
    await ticks(5)
    var shown: String = game.trials.bay_hint()
    var gear: int = car.current_gear
    car.current_gear = -1
    check(shown.contains("под углом") and game.trailer_rig.reverse_blocked() and game.trials.bay_hint()=="","the warning about a folded trailer comes before the bay hint (%s)" % shown)
    car.current_gear = gear
    await dock(2,Vector2(BAY.x,394.5))
    await ticks(30)
    check(game.hint.text=="БОКС  ·  подай прицеп глубже","too shallow (%s)" % game.hint.text)
    await dock(2,Vector2(BAY.x,370.0))
    await ticks(30)
    await dock(2,Vector2(BAY.x+2.4,400.0))
    await ticks(30)
    check(game.hint.text=="БОКС  ·  прицеп у самой линии, подай к середине" and hint_fits(),"across a side line (%s)" % game.hint.text)
    await dock(2,Vector2(BAY.x,407.0))
    await ticks(30)
    check(game.hint.text=="БОКС  ·  слишком глубоко, подай вперёд","too deep (%s)" % game.hint.text)
    await dock(2,Vector2(BAY.x,370.0))
    await ticks(30)
    await dock(2,BAY,10.0)
    await ticks(180)
    check(book.record("bay/2")==3.0 and said==(["Лодка в боксе  ·  звёзд: 1 из 3"] as Array[String]),"10 degrees give one star, the record stays (%s, %.0f)" % [said,book.record("bay/2")])
    await dock(2,Vector2(BAY.x,370.0))
    await ticks(30)
    await dock(2,BAY)
    await ticks(30)
    game.trailer_rig.detach()
    await ticks(360)
    check(said.is_empty(),"a trailer left in the bay gives nothing (%s)" % [said])
    # The side of the trailer covers the right cone of the first bay.
    var cone := TrailerLayout.REVERSE_CONE
    await dock(1,Vector2(TrailerLayout.REVERSE_BAYS_X[0]+cone.x-0.5,cone.y+1.0))
    await ticks(30)
    await dock(1,Vector2(TrailerLayout.REVERSE_BAYS_X[0],400.0))
    await ticks(180)
    check(book.record("bay/1")==2.0 and said==(["Кросскарт в боксе  ·  звёзд: 2 из 3  ·  конус задет"] as Array[String]),"a cone on the way in costs a star (%s)" % [said])
    # Now the cone is 0.6 m ahead of the bumper of the van.
    await dock(1,Vector2(TrailerLayout.REVERSE_BAYS_X[0],370.0))
    await ticks(30)
    await dock(1,Vector2(TrailerLayout.REVERSE_BAYS_X[0]+cone.x,cone.y+0.6+2.26+game.trailer_rig.hitch_offset().z+game.trailer_rig.LENGTHS[1]))
    await ticks(30)
    await dock(1,Vector2(TrailerLayout.REVERSE_BAYS_X[0],400.0))
    await ticks(180)
    check(said==(["Кросскарт в боксе  ·  звёзд: 3 из 3"] as Array[String]),"a cone ahead of the bumper is not a touch (%s)" % [said])
    game._set_eight_variant(0)
    var free: float = TrailerLayout.REVERSE_BAYS_X[2] # the boat still stands in the middle bay
    await dock(0,Vector2(free,370.0))
    await ticks(30)
    await dock(0,Vector2(free,400.0))
    await ticks(180)
    check(book.record("bay/0")>=1.0 and said.size()==1 and said[0].begins_with("Мотоцикл в боксе"),"the 8x8 takes part (%s, %.0f)" % [said,book.record("bay/0")])
    # 1.49 m from the axis of the vehicle: the wide 8x8 touches the cone, the ordinary van would not.
    await dock(0,Vector2(free,370.0))
    await ticks(30)
    await dock(0,Vector2(free+cone.x+1.49,cone.y+game.trailer_rig.hitch_offset().z+game.trailer_rig.LENGTHS[0]))
    await ticks(30)
    await dock(0,Vector2(free,400.0))
    await ticks(180)
    check(said==(["Мотоцикл в боксе  ·  звёзд: 2 из 3  ·  конус задет"] as Array[String]),"the 8x8 touches cones with its own width (%s)" % [said])
    game.trailer_rig.detach()
    game._set_eight_variant(-1)
    release()

## Moves the van without `_teleport`, which ends the attempts and the taxi ride.
func place(at: Vector2, yaw: float) -> void:
    car.transform = Transform3D(Basis(Vector3.UP,yaw),Vector3(at.x,game.course.sample(at.x,at.y)+0.65,at.y))
    PhysicsServer3D.body_set_state(car.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,car.transform)
    car.linear_velocity = Vector3.ZERO
    car.angular_velocity = Vector3.ZERO

func house(id: String) -> Area3D:
    return game.cardboard_town.get_node("Buildings/"+id)

## Stands still at `at` from the centre of the cardboard town, in a town that is whole again.
func enter_town(at: Vector2, yaw: float) -> void:
    release()
    await quiet()
    game._teleport(Vector3(PAD.x,game.course.sample(PAD.x,PAD.y)+0.65,PAD.y),PI)
    await ticks(5)
    var p: Vector2 = CardboardTown.CENTER+at
    game._teleport(Vector3(p.x,game.course.sample(p.x,p.y)+0.65,p.y),yaw)
    Input.action_press("Brakes")
    await ticks(60)
    release()
    game.message.text = ""
    listen()

## Steers for `at` (from the centre of the town) at up to 8 m/s, slower in a turn.
func steer_to(at: Vector2) -> void:
    var way: Vector2 = CardboardTown.CENTER+at-Vector2(car.position.x,car.position.z)
    var forward := -car.global_basis.z
    var adjust := wrapf(atan2(way.x,way.y)-atan2(forward.x,forward.z),-PI,PI)
    release()
    if absf(adjust)>0.035:
        Input.action_press("Steer Left" if adjust>0.0 else "Steer Right",clampf(absf(adjust)*1.6,0.0,1.0))
    var wanted := lerpf(8.0,4.5,clampf(absf(adjust),0.0,1.0))
    var speed := car.linear_velocity.length()
    if speed<wanted:
        Input.action_press("Throttle")
    elif speed>wanted+1.5:
        Input.action_press("Brakes",0.5)

## Drives into the houses in this order; the next one is the target once the last one is down.
## Returns the longest time between two houses, or INF after `seconds` without the last one.
func smash(route: Array[String], seconds: float) -> float:
    var longest := 0.0
    var since := 0
    var next := 0
    for i in roundi(seconds*120.0):
        while next<route.size() and house(route[next]).get_meta("broken"):
            if next>0:
                longest = maxf(longest,since/120.0)
            print("TOWN %s at %.1f s, %.1f s after the last" % [route[next],i/120.0,since/120.0])
            since = 0
            next += 1
        if next==route.size():
            release()
            return longest
        var p := house(route[next]).position
        steer_to(Vector2(p.x,p.z)-CardboardTown.CENTER)
        await ticks(1)
        since += 1
    release()
    print("TOWN stopped before ",route[next]," at ",car.position)
    return INF

func stop() -> void:
    release()
    Input.action_press("Brakes")
    await ticks(120)
    release()

func _streak() -> void:
    var town: Node3D = game.cardboard_town
    var book: RefCounted = game.logbook
    var trials: Node = game.trials
    game.set_mode(1,false)
    await enter_town(Vector2(0.0,-14.0),PI)
    check(town.houses_broken()==0 and trials.hud()=="","the town is whole (%d)" % town.houses_broken())
    await smash(["StarterHouse","Lookout"],20.0)
    await stop()
    check(town.houses_broken()==2 and trials.hud()=="КАРТОН  2 / 12","the hint line counts the houses (%d, %s)" % [town.houses_broken(),trials.hud()])
    check(said.is_empty() and book.record("cardboard/streak")==0.0,"no result while the window is open (%s)" % [said])
    await ticks(1260)
    check(book.record("cardboard/streak")==2.0 and trials.hud()=="","two houses are a streak of 2 (%.0f)" % book.record("cardboard/streak"))
    check(said==(["Картон: 2 подряд  ·  рекорд 2  ·  отъедь, и городок соберётся заново"] as Array[String]),"the result is announced (%s)" % [said])
    check(trials.section()["rows"][3]==["Картонный городок  ·  подряд 2 / 12",0],"the row of the town (%s)" % [trials.section()["rows"][3]])

    # The right leg of the arch.
    await enter_town(Vector2(4.68,26.0),PI)
    for i in 1200:
        if house("EntryArch").get_meta("broken"):
            break
        steer_to(Vector2(4.68,45.0))
        await ticks(1)
    await ticks(2)
    check(house("EntryArch").get_meta("broken") and town.houses_broken()==0 and trials.hud()=="","the arch is not a house (%d)" % town.houses_broken())
    release()

    # A take-off closes the streak with its result; a house broken in flight is not in any streak.
    book._cfg.set_value("records","cardboard/streak",0.0)
    await enter_town(Vector2(0.0,-14.0),PI)
    await smash(["StarterHouse","Lookout"],20.0)
    await stop()
    check(trials.streak.count==2 and said.is_empty() and game.flight.can_start(),"a streak of 2 before the take-off (%d, %s)" % [trials.streak.count,said])
    await quiet()
    await press("toggle_flight")
    var takeoff: String = game.message.text
    check(game.flight.active and trials.streak.count==0 and takeoff.length()>0 and said.is_empty(),"the take-off line comes first (%s, %s)" % [takeoff,said])
    await ticks(280)
    check(game.message.text==takeoff and said.is_empty(),"and stays for its time (%s)" % game.message.text)
    await ticks(30)
    check(game.flight.active and said==(["Картон: 2 подряд  ·  рекорд 2  ·  отъедь, и городок соберётся заново"] as Array[String]) and book.record("cardboard/streak")==2.0 and trials.streak.count==0,"the take-off closes the streak with its result (%s, %.0f)" % [said,book.record("cardboard/streak")])
    town._impact(car,house("Kiosk"),Vector3(0.0,0.0,5.0))
    await ticks(10)
    check(game.flight.active and town.houses_broken()==3 and trials.streak.count==0,"a house broken in flight does not start a streak (%d)" % trials.streak.count)
    game.flight.toggle_landing()
    for i in 2400:
        if not game.flight.active:
            break
        await ticks(1)
    await ticks(2)
    town._impact(car,house("Depot"),Vector3(0.0,0.0,5.0))
    await ticks(2)
    check(not game.flight.active and town.houses_broken()==4 and trials.streak.count==1,"after the landing a new streak starts from 1 (%d)" % trials.streak.count)
    await ticks(1260)
    check(said.size()==1 and book.record("cardboard/streak")==2.0,"the closed streak has one result (%s)" % [said])

    # R ends the streak and saves it; what falls in a timed run is not in it.
    book._cfg.set_value("records","cardboard/streak",0.0)
    await enter_town(Vector2(0.0,-14.0),PI)
    await smash(["StarterHouse","Lookout"],20.0)
    await stop()
    town._impact(car,house("Kiosk"),Vector3(0.0,0.0,5.0))
    await ticks(2)
    var before: int = trials.streak.count
    Input.action_press("reset_car")
    await ticks(2)
    Input.action_release("reset_car")
    await ticks(1260)
    check(before==3 and trials.streak.count==0 and said.is_empty() and book.record("cardboard/streak")==3.0,"recovery saves a streak of %d without a message (%s, %.0f)" % [before,said,book.record("cardboard/streak")])
    book._cfg.set_value("records","cardboard/streak",0.0)
    await enter_town(Vector2(0.0,-14.0),PI)
    town._impact(car,house("StarterHouse"),Vector3(0.0,0.0,5.0))
    town._impact(car,house("Lookout"),Vector3(0.0,0.0,5.0))
    await ticks(2)
    before = trials.streak.count
    game._new_run()
    await ticks(2)
    town._impact(car,house("Kiosk"),Vector3(0.0,0.0,5.0))
    var broken: int = town.houses_broken()
    await ticks(2)
    check(before==2 and broken>0 and not game.free_mode and trials.streak.count==0 and trials.hud()=="" and book.record("cardboard/streak")==2.0,"a timed run ends the streak, saves it and counts no houses (%d, %d, %d, %.0f)" % [before,broken,trials.streak.count,book.record("cardboard/streak")])
    game._open_world()
    book._cfg.set_value("records","cardboard/streak",0.0)
    await enter_town(Vector2(0.0,-14.0),PI)
    town._impact(car,house("StarterHouse"),Vector3(0.0,0.0,5.0))
    await ticks(2)
    before = trials.streak.count
    trials.cancel()
    check(before==1 and trials.streak.count==0 and book.record("cardboard/streak")==0.0,"a single house is not saved (%.0f)" % book.record("cardboard/streak"))

    # Stars: four houses give the first one, five no other.
    for sample: Array in [[4,"Картон: 4 подряд  ·  рекорд 4  ·  звёзд: 1 из 3"],[5,"Картон: 5 подряд  ·  рекорд 5"]]:
        await enter_town(Vector2(0.0,-14.0),PI)
        place(PAD,PI)
        await ticks(5)
        trials.streak.count = sample[0]
        trials.streak._pause = trials.streak.WINDOW
        await ticks(5)
        check(said==([sample[1]] as Array[String]),"a streak of %d (%s)" % [sample[0],said])
    book._cfg.set_value("records","cardboard/streak",2.0)

    # Far enough away the town is whole again before the window closes: nothing to drive away for.
    await enter_town(Vector2(0.0,-14.0),PI)
    await smash(["StarterHouse","Lookout"],20.0)
    await stop()
    before = trials.streak.count
    place(PAD,PI)
    await ticks(1260)
    check(before==2 and town.houses_broken()==0 and said==(["Картон: 2 подряд  ·  рекорд 2"] as Array[String]),"no call to drive away from a town that is whole again (%s)" % [said])

## The proof that three stars are in reach: a scripted driver on the ground takes the whole town.
func _full_streak() -> void:
    game.set_mode(1,false)
    await enter_town(Vector2(46.0,-24.0),PI*0.5)
    var longest := await smash(TOWN_ROUTE,90.0)
    await stop()
    print("CALIBRATION longest pause in the town ",longest)
    check(game.logbook.record("cardboard/streak")==12.0 and game.cardboard_town.houses_broken()==CardboardTown.HOUSES,"twelve houses in a row, at most %.1f s apart (%.0f)" % [longest,game.logbook.record("cardboard/streak")])
    check(said==(["Картон: 12 подряд  ·  рекорд 12  ·  звёзд: 3 из 3"] as Array[String]),"the whole town is announced at once (%s)" % [said])

## Brings all four trials to the frame in which free roam gives their results, and returns the messages.
## They wait in the queue, because a timed run and practice send a van that far from the route back at once
## and put their own text over any other. The records start empty.
func ripe_results() -> Array[String]:
    var trials: Node = game.trials
    var book: RefCounted = game.logbook
    if book._cfg.has_section("records"):
        book._cfg.erase_section("records")
    game.notices._messages.clear()
    game.notices._hold = 60.0
    place(Vector2(ClayClimb.X,571.0),PI)
    trials.clay._state = ClayTrial.State.CLIMBING
    trials.clay._mode = 2
    trials.clay._farthest = 31.0
    for i in 240:
        trials.slide.step(1.0/120.0,10.0,30.0,true)
    trials.slide._gap = DriftScore.GRACE
    trials.streak._broken = game.cardboard_town.houses_broken()
    trials.streak.count = 5
    trials.streak._pause = trials.streak.WINDOW
    await ticks(1)
    var rig: Node3D = game.trailer_rig
    var boat: RigidBody3D = rig.trailers[2]
    var axle := Vector2(TrailerLayout.REVERSE_BAYS_X[1],400.0)
    place(axle-Vector2(0.0,rig.LENGTHS[2]+rig.hitch_offset().z),0.0)
    boat.global_transform = Transform3D(Basis(Vector3.UP,PI),Vector3(axle.x,game.course.sample(axle.x,axle.y)+rig.PARK_HEIGHT,axle.y))
    PhysicsServer3D.body_set_state(boat.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,boat.global_transform)
    rig._connect_hitch(boat)
    trials.bay._kind = 2
    trials.bay._over = false
    trials.bay._cone = false
    trials.bay._still = trials.bay.HOLD
    await ticks(1)
    rig.detach()
    var out: Array[String] = game.notices._messages.duplicate()
    game.notices._messages.clear()
    game.notices._hold = 0.0
    return out

## Of the four, only the streak is written: it was driven before the mode changed, and is saved without a message.
func only_streak() -> bool:
    var cfg: ConfigFile = game.logbook._cfg
    return cfg.has_section("records") and cfg.get_section_keys("records")==PackedStringArray(["cardboard/streak"]) and game.logbook.record("cardboard/streak")==5.0

## Outside free roam nothing counts, however close to a result it is.
func _other_modes() -> void:
    var book: RefCounted = game.logbook
    var kept := {}
    for key in book._cfg.get_section_keys("records"):
        kept[key] = book.record(key)
    var words := await ripe_results()
    check(words.size()==4 and words[0].begins_with("Глина · 4L: вершина!") and words[1].begins_with("Занос: 200") and words[2].begins_with("Картон: 5 подряд") and words[3].begins_with("Лодка в боксе") and book._cfg.get_section_keys("records").size()==4,"in free roam all four trials give a result (%s)" % [words])
    await press("stage_1")
    check(game.practice and not game.free_mode,"section practice has begun")
    words = await ripe_results()
    check(game.practice and words.is_empty() and only_streak(),"section practice gives no messages and no records of its own (%s)" % [words])
    game._open_world()
    await press("switch_mode")
    check(not game.free_mode and not game.practice,"a timed run has begun")
    words = await ripe_results()
    check(not game.free_mode and words.is_empty() and only_streak(),"a timed run gives no messages and no records of its own (%s)" % [words])
    game._open_world()
    await press("toggle_taxi")
    var taxi: Node3D = game.taxi
    var stop_place: Dictionary = taxi.stops[0]
    place(stop_place["park"],stop_place["yaw"])
    Input.action_press("Brakes")
    for i in 600:
        if taxi.state==taxi.CARRYING:
            break
        await ticks(1)
    release()
    check(taxi.enabled and is_instance_valid(taxi.passenger) and taxi.state==taxi.CARRYING,"a passenger is on board")
    words = await ripe_results()
    check(is_instance_valid(taxi.passenger) and words.is_empty() and only_streak(),"a taxi ride with a passenger gives no messages and no records of its own (%s)" % [words])
    taxi.set_enabled(false)
    game._open_world()
    for key in kept:
        book._cfg.set_value("records",key,kept[key])
    book.dirty = true
    book.flush()

## The stars come from the records of the logbook, also after a new start of the game.
func _restart() -> void:
    var saved := ConfigFile.new()
    saved.load(PATH)
    var read := func(key: String) -> float: return saved.get_value("records",key,0.0)
    var stars: int = ClayTrial.stars(range(4).map(func(mode: int) -> float: return read.call("clay/%d" % mode)))
    stars += DriftScore.stars(read.call("drift/best"))
    stars += int(range(BayTrial.HALF_WIDTHS.size()).map(func(kind: int) -> float: return read.call("bay/%d" % kind)).max())
    stars += CardboardStreak.stars(int(read.call("cardboard/streak")))
    var before: Dictionary = game.trials.section()
    check(before["rows"].size()==4 and stars>0 and game.trials.total_stars()==stars and before["stars"]==stars,"four rows, the total is the sum over the records (%d, %d)" % [stars,game.trials.total_stars()])
    game.free()
    for i in 2:
        await physics_frame
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    await ticks(40)
    check(game.trials.section()==before,"a new start of the game shows the same stars (%s)" % [game.trials.section()])

func _journal() -> void:
    game._show_map(true,1)
    check(game.journal.sections.any(func(part: Dictionary) -> bool: return part["title"]=="ИСПЫТАНИЯ"),"the logbook page gets the section")
    game._show_map(false)
    for mode in 4:
        game.logbook.submit("clay/%d" % mode,32.0)
    var rows: Array = game.trials.section()["rows"]
    var row: Array = rows[0]
    check(row==["Глина, м  ·  2H 32  ·  4H 32  ·  4L 32  ·  БЛОК 32",3],"four tops give three stars (%s)" % [row])
    check(rows[1]==["Дрифт  ·  лучший занос %d" % game.logbook.record("drift/best"),3],"the drift row (%s)" % [rows[1]])
    for kind in 4:
        game.logbook.submit("bay/%d" % kind,3.0)
    check(game.trials.section()["rows"][2]==["Задний ход с прицепом  ·  прицепов 4 / 4",3],"the bay row (%s)" % [game.trials.section()["rows"][2]])
    check(rows[3]==["Картонный городок  ·  подряд 12 / 12",3],"the row of the whole town (%s)" % [rows[3]])
    check(game.trials.total_stars()==12,"the total sums the rows (%d)" % game.trials.total_stars())
    # A logbook edited by hand.
    game.logbook._cfg.set_value("records","bay/1",16.0)
    check(game.trials.section()["rows"][2][1]==3 and game.trials.total_stars()==12,"a trial never has more than three stars (%s)" % [game.trials.section()])
    game.logbook._cfg.set_value("records","bay/1",3.0)
    game.logbook.submit("drift/best",888888.0)
    for line: Array in game.trials.section()["rows"]:
        var free: float = game.journal.row_width(game.journal.size.x,line[1])
        var width := ThemeDB.fallback_font.get_string_size(line[0],HORIZONTAL_ALIGNMENT_LEFT,-1,game.journal.MIN_FONT).x
        check(width<=free,"the row fits the page (%.0f of %.0f px): %s" % [width,free,line[0]])
