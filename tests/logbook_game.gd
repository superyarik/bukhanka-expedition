extends SceneTree
## The game fills the logbook: places, distance, flight, taxi, washes, cardboard, and a restart keeps them.
const Logbook = preload("res://logbook.gd")
const PATH := "user://logbook-test.cfg"
var game: Node3D
var car: Vehicle
var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func start_game() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car

## What a new start of the game would read from the disk.
func saved() -> RefCounted:
    var book := Logbook.new()
    book.load_from(PATH)
    return book

func teleport(x: float, z: float) -> void:
    game._teleport(Vector3(x,game.course.sample(x,z)+0.7,z),PI)

## Holds the throttle and returns the length of the path really covered.
func drive(n: int, flat := false) -> float:
    var path := 0.0
    var last := car.global_position
    Input.action_press("Throttle")
    for i in n:
        await physics_frame
        var step := car.global_position-last
        path += Vector2(step.x,step.z).length() if flat else step.length()
        last = car.global_position
    Input.action_release("Throttle")
    return path

## Contents of the player's own logbook; empty when there is none.
func player_file() -> PackedByteArray:
    return FileAccess.get_file_as_bytes(Logbook.DEFAULT_PATH) if FileAccess.file_exists(Logbook.DEFAULT_PATH) else PackedByteArray()

func _probe() -> void:
    for old in [PATH,PATH+".tmp"]:
        if FileAccess.file_exists(old):
            DirAccess.remove_absolute(old)
    var own := player_file()
    start_game()
    if game.get("logbook") == null:
        check(false,"the game has a logbook")
        quit(1)
        return
    check(game.logbook.path=="user://logbook-test.cfg","a test has its own logbook file (%s)" % game.logbook.path)
    await ticks(40)
    check(is_same(game.found_places,game.logbook.places),"the map and the logbook share one set of places")
    check(game.found_places.is_empty() and game.map_discovery.text=="Места  0 / 15","a new player has no places")

    teleport(468.0,65.0)
    await ticks(40)
    check(game.logbook.places.has("ford"),"the ford is entered in the logbook")
    check(game.message.text=="Найдено 1 / 15: Каменный брод  ·  Держись вех и включи пониженную","the message counts the places (%s)" % game.message.text)
    check(saved().places.has("ford"),"the ford is on disk at once")

    game.free()
    await ticks(2)
    start_game()
    check(game.found_places.has("ford"),"the ford survives a restart")
    check(game.map_discovery.text=="Места  1 / 15","the map label shows the loaded places (%s)" % game.map_discovery.text)
    check(is_same(game.free_map.discovered,game.logbook.places) and is_same(game.expanded_map.discovered,game.logbook.places),"both maps show the loaded places")
    await ticks(100)

    var before: float = game.logbook.count("ground_m")
    var path := await drive(360)
    var gained: float = game.logbook.count("ground_m")-before
    check(path>3.0 and absf(gained-path)<path*0.15,"3 s of driving are measured (%.2f of %.2f m)" % [gained,path])

    before = game.logbook.count("ground_m")
    var from := car.global_position
    var z: float = from.z+300.0
    game._teleport(game.course.point_at(z)+Vector3.UP*0.63,game.course.yaw_at(z))
    var jump := car.global_position.distance_to(from)
    await ticks(60)
    gained = game.logbook.count("ground_m")-before
    check(jump>=300.0 and gained<1.0,"a %.0f m teleport is not driving (%.2f m)" % [jump,gained])
    game.reset_vehicle()
    Input.action_press("Brakes") # the road here has a 2% grade
    await ticks(100)
    before = game.logbook.count("ground_m")
    from = car.global_position
    await ticks(1200)
    Input.action_release("Brakes")
    gained = game.logbook.count("ground_m")-before
    check(car.global_position.distance_to(from)<0.5 and gained<0.5,"10 s of standing add nothing (%.2f m)" % gained)

    Input.action_press("toggle_flight")
    await ticks(2)
    Input.action_release("toggle_flight")
    await ticks(230)
    before = game.logbook.count("ground_m")
    var air: float = game.logbook.count("air_m")
    path = await drive(360,true)
    gained = game.logbook.count("air_m")-air
    check(game.flight.active and path>5.0 and absf(gained-path)<path*0.15,"3 s of flight are measured (%.2f of %.2f m)" % [gained,path])
    check(game.logbook.count("ground_m")==before,"flight is not driving")
    game.reset_vehicle()
    await ticks(100)

    game.taxi.rides += 1
    await ticks(3)
    check(game.logbook.count("taxi")==1.0 and saved().count("taxi")==1.0,"a taxi ride is counted and saved")
    game.local_wash.completed += 1
    await ticks(3)
    check(game.logbook.count("washes")==1.0 and saved().count("washes")==1.0,"a wash is counted and saved")
    var town: Node3D = game.course.get_node("CardboardTown")
    town.broken_total += 2
    await ticks(3)
    check(game.logbook.count("houses")==2.0 and saved().count("houses")==2.0,"smashed cardboard is counted and saved")
    for id in ["StarterHouse","EntryArch"]:
        town._impact(car,town.get_node("Buildings/"+id),Vector3(0.0,0.0,5.0))
    await ticks(3)
    check(town.broken_total==4 and saved().count("houses")==4.0,"a house and the arch count one each")

    game.logbook.add("ground_m",999.0-game.logbook.count("ground_m"))
    var told := false
    Input.action_press("Throttle")
    for i in 600:
        await physics_frame
        if game.message.text=="Пробег: 1 км":
            told = true
            break
    Input.action_release("Throttle")
    check(told and game.logbook.count("ground_m")>=1000.0,"the first kilometre is announced")

    await drive(120)
    check(game.logbook.dirty and saved().count("ground_m")<game.logbook.count("ground_m"),"the odometer is not written on every tick")
    game._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
    check(is_equal_approx(saved().count("ground_m"),game.logbook.count("ground_m")),"a paused application saves the distance")
    for what in [Node.NOTIFICATION_WM_CLOSE_REQUEST,Node.NOTIFICATION_WM_GO_BACK_REQUEST,Node.NOTIFICATION_APPLICATION_FOCUS_OUT]:
        game.logbook.add("ground_m",5.0)
        game._notification(what)
        check(not game.logbook.dirty and is_equal_approx(saved().count("ground_m"),game.logbook.count("ground_m")),"notification %d saves the distance" % what)

    game.reset_vehicle()
    Input.action_press("Brakes")
    await ticks(100)
    game.logbook.add("ground_m",1.0)
    for i in 2500:
        await physics_frame
        if not game.logbook.dirty:
            break
    check(not game.logbook.dirty,"the distance is saved within 20 s")
    game.logbook.add("ground_m",1.0)
    await ticks(2280)
    check(game.logbook.dirty,"no second write for 19 s")
    await ticks(240)
    check(not game.logbook.dirty and is_equal_approx(saved().count("ground_m"),game.logbook.count("ground_m")),"the next write comes after 20 s")
    Input.action_release("Brakes")

    game._new_run()
    await ticks(60)
    before = game.logbook.count("ground_m")
    path = await drive(360)
    gained = game.logbook.count("ground_m")-before
    check(not game.free_mode and gained>3.0 and absf(gained-path)<path*0.15,"a timed run adds distance (%.2f of %.2f m)" % [gained,path])
    var known: int = game.found_places.size()
    game.discovery_cooldown = 0.0
    teleport(218.0,-69.0)
    await ticks(3)
    check(game.found_places.size()==known and not game.found_places.has("cardboard"),"a timed run discovers nothing")

    game._open_world()
    for site: Dictionary in game.course.exploration_places():
        if site["id"]!="cardboard":
            game.logbook.mark_place(site["id"])
    check(game.found_places.size()==14,"fourteen places are known")
    teleport(218.0,-69.0)
    await ticks(40)
    check(game.message.text=="Все 15 мест найдены!","the last place is celebrated (%s)" % game.message.text)
    check(game.map_discovery.text=="Места  15 / 15" and saved().places.size()==15,"all places are on the map and on disk")

    # The warnings of the logbook printed here are expected.
    game.logbook.path = "user://no-such-dir/logbook.cfg"
    game.logbook.add("taxi",1.0)
    game.logbook.flush()
    await ticks(3)
    check(game.logbook.save_failed and game.message.text=="Бортжурнал не сохраняется: проверь свободное место","a failed save is reported (%s)" % game.message.text)
    game.message.text = ""
    game.logbook.path = PATH
    game.logbook.flush()
    await ticks(3)
    game.logbook.path = "user://no-such-dir/logbook.cfg"
    game.logbook.add("taxi",1.0)
    game.logbook.flush()
    await ticks(3)
    check(game.logbook.save_failed and game.message.text=="","the failure is reported once per session (%s)" % game.message.text)
    game.logbook.path = PATH
    check(player_file()==own,"the player's logbook is not touched")

    print("LOGBOOK GAME failures=",failures)
    quit(int(failures!=0))
