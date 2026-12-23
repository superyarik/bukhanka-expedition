extends SceneTree
## Cargo hauls in the game: the unloading zones, the start by coupling, delivery and its stars, the integrity
## that belongs to the trailer, recovery, the way home, and the modes in which nothing runs.
const DriftLayout = preload("res://drift_layout.gd")
const PATH := "user://logbook-test.cfg"
const BOAT := 2
const FIELD := Vector2(236.0,378.0) # open asphalt of the trailer yard, off the bays and the parking places
const YAW := PI # of a trailer placed by the test: drawbar to -Z
var Routes: GDScript
var game: Node3D
var car: Vehicle
var hauls: Node
var rig: Node3D
var boat: RigidBody3D
var failures := 0
var said: Array[String] = [] # all messages since the last `listen()`
var heard := ""

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame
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

## Waits until the next message can come out at once.
func quiet() -> void:
    await seconds(game.notices.MESSAGE_TIME+0.05)

func press(action: String) -> void:
    Input.action_press(action)
    await ticks(2)
    Input.action_release(action)

func ground(at: Vector2, up: float) -> Vector3:
    return Vector3(at.x,game.course.sample(at.x,at.y)+up,at.y)

func move(trailer: RigidBody3D, at: Vector2, yaw: float) -> void:
    trailer.global_transform = Transform3D(Basis(Vector3.UP,yaw),ground(at,rig.PARK_HEIGHT))
    PhysicsServer3D.body_set_state(trailer.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,trailer.global_transform)

## Puts the uncoupled trailer with its axle at `at` and the van in front of its drawbar.
func line_up(trailer: RigidBody3D, at: Vector2, yaw: float) -> void:
    var way := Vector2(sin(yaw),cos(yaw))
    var van: Vector2 = at+way*(rig.LENGTHS[int(trailer.get_meta("kind"))]+rig.hitch_offset().z)
    game._teleport(ground(van,0.65),yaw+PI)
    move(trailer,at,yaw)
    Input.action_press("Brakes")
    await ticks(90)

func couple(trailer: RigidBody3D, at: Vector2, yaw: float) -> void:
    await line_up(trailer,at,yaw)
    await quiet()
    listen()
    rig._connect_hitch(trailer)
    await ticks(5)

## Couples the boat in its own bay, as the player does: a new haul.
func start() -> void:
    await line_up(boat,rig.Layout.PARKS[BOAT],0.0)
    await quiet()
    listen()
    await press("trailer_hitch")
    await ticks(5)

## The coupled vehicle and trailer stand in the zone all at once; the coupling is made again there.
func deliver_boat(route: Dictionary) -> void:
    await couple(boat,route["center"],route["yaw"])

func in_play() -> bool:
    return game.haul_label.visible and not hauls.hud().is_empty()

func _probe() -> void:
    for old in [PATH,PATH+".tmp"]:
        if FileAccess.file_exists(old):
            DirAccess.remove_absolute(old)
    if ResourceLoader.exists("res://haul_routes.gd"):
        Routes = load("res://haul_routes.gd")
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    await ticks(40)
    if Routes==null or game.get("hauls")==null:
        check(false,"the game has cargo hauls")
        quit(1)
        return
    hauls = game.hauls
    rig = game.trailer_rig
    boat = rig.trailers[BOAT]
    _shapes()
    for route: Dictionary in Routes.TRAILER_ROUTES:
        _zone(route)
    _all_zones()
    await ticks(2)
    check(hauls.hud()=="" and hauls.target()==null and not game.haul_label.visible,"nothing runs before a trailer is coupled")
    var route: Dictionary = Routes.TRAILER_ROUTES.filter(func(r: Dictionary) -> bool: return r["id"]=="boat")[0]
    await _delivery(route)
    await _return()
    await _fewer_stars(route)
    await _left_in_the_field()
    await _recovery(route)
    await _brought_home()
    await _bay_taken(route)
    await _every_route()
    await _wrong_zone()
    await _hints()
    await _messages()
    await _with_trials()
    await _timed_run()
    _journal()
    print("HAULS failures=",failures)
    quit(int(failures!=0))

func _shapes() -> void:
    var size: Vector2 = Routes.ZONE_SIZE
    var center := Vector2(10.0,-20.0)
    for yaw: float in [0.0,0.7]:
        var ring: PackedVector2Array = Routes.corners(center,yaw,size)
        check(ring.size()==4 and Array(ring).all(func(p: Vector2) -> bool: return Routes.inside(center,yaw,size,p)),"yaw %.1f: the corners are inside" % yaw)
        var out := 0
        for i in 4:
            var middle := (ring[i]+ring[(i+1)%4])*0.5
            var away := (middle-center).normalized()
            out += int(not Routes.inside(center,yaw,size,middle+away*0.1) and Routes.inside(center,yaw,size,middle-away*0.1))
        check(out==4,"yaw %.1f: 0.1 m past each side is outside" % yaw)
    var ahead := center+Vector2(sin(0.7),cos(0.7))*7.9
    check(Routes.inside(center,0.7,size,ahead) and not Routes.inside(center,-0.7,size,ahead),"yaw turns the zone like a node of the scene")

func _road_gap(ring: PackedVector2Array) -> float:
    var gap := INF
    for path: PackedVector2Array in game.course.map_paths():
        for i in path.size()-1:
            for j in 4:
                var near := Geometry2D.get_closest_points_between_segments(path[i],path[i+1],ring[j],ring[(j+1)%4])
                gap = minf(gap,near[0].distance_to(near[1]))
    return gap

func _zone(route: Dictionary) -> void:
    var center: Vector2 = route["center"]
    var yaw: float = route["yaw"]
    var size: Vector2 = Routes.ZONE_SIZE
    var id: String = route["id"]
    var site: Dictionary = game.course.exploration_places().filter(func(s: Dictionary) -> bool: return s["id"]==route["place"])[0]
    var far := center.distance_to(Vector2(site["x"],site["z"]))
    check(site["name"]==route["to"] and far<=80.0,"%s: the zone is %.1f m from %s" % [id,far,site["name"]])
    var points := Routes.corners(center,yaw,size) as PackedVector2Array
    points.append(center)
    var heights: Array = Array(points).map(func(p: Vector2) -> float: return game.course.sample(p.x,p.y))
    check(heights.max()-heights.min()<=0.6,"%s: %.2f m of height difference" % [id,heights.max()-heights.min()])
    check(_road_gap(Routes.corners(center,yaw,size))>=6.0,"%s: %.1f m to the nearest road" % [id,_road_gap(Routes.corners(center,yaw,size))])
    var blocked := 0
    var space := game.get_world_3d().direct_space_state
    for x: float in [-0.98,0.0,0.98]:
        for z: float in [-0.98,0.0,0.98]:
            var spot := center+Vector2(x*size.x*0.5,z*size.y*0.5).rotated(-yaw)
            var level: float = game.course.sample(spot.x,spot.y)
            var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(spot.x,level+30.0,spot.y),Vector3(spot.x,level-5.0,spot.y)))
            blocked += int(hit.is_empty() or not hit["collider"].has_meta("expedition_terrain_surface") or absf(hit["position"].y-level)>0.3)
    check(blocked==0,"%s: nine rays from above meet only the ground (%d do not)" % [id,blocked])
    # The ground of the game is a mesh, in places a little higher than `sample`: there it would hide the paint.
    var ring: PackedVector2Array = Routes.corners(center,yaw,size)
    var least := INF
    for i in 4:
        for step in 32:
            var p: Vector2 = ring[i].lerp(ring[(i+1)%4],step/32.0)
            var level: float = game.course.sample(p.x,p.y)
            var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x,level+30.0,p.y),Vector3(p.x,level-5.0,p.y)))
            least = minf(least,level+hauls.PAINT_LIFT-hit["position"].y if not hit.is_empty() else -INF)
    check(least>=0.02,"%s: the outline lies at least %.3f m above the ground" % [id,least])
    check(hauls.find_children("*","CollisionObject3D",true,false).is_empty(),"%s: paint and sign have no collision" % id)

func _all_zones() -> void:
    var routes: Array = Routes.TRAILER_ROUTES
    check(routes.map(func(r: Dictionary) -> String: return r["id"])==["moto","kart","boat","car"] and routes.map(func(r: Dictionary) -> int: return r["kind"])==[0,1,2,3],"four routes in the order of the trailers")
    var rings: Array = routes.map(func(r: Dictionary) -> PackedVector2Array: return Routes.corners(r["center"],r["yaw"],Routes.ZONE_SIZE))
    var shared := 0
    for i in rings.size():
        for j in i:
            shared += Geometry2D.intersect_polygons(rings[i],rings[j]).size()
    check(shared==0,"the zones do not overlap")
    for i in routes.size():
        if routes[i]["place"]=="drift":
            check(Array(rings[i]).all(func(p: Vector2) -> bool: return not DriftLayout.PAD.grow(3.0).has_point(p)),"%s: all corners are off the drift pad (%s)" % [routes[i]["id"],rings[i]])

func _delivery(route: Dictionary) -> void:
    await start()
    var key := "цель — на карте" if game.touch_ui else "K — карта"
    check(rig.attached==boat and heard=="Рейс: Лодка → Каменный брод  ·  "+key,"coupling in the bay starts the haul (%s)" % [said])
    check(hauls.target()==route["center"],"the target is the centre of the zone")
    check(in_play() and game.haul_label.text.contains("ГРУЗ 100 %") and game.haul_label.text.contains("Каменный брод"),"the line shows the cargo (%s)" % game.haul_label.text)
    var line: Rect2 = game.haul_label.get_global_rect()
    check(line.end.x<game.MENU_BUTTON.position.x and line.position.y>=game.message.position.y+20.0,"the line lies below the messages and left of the menu button (%s)" % line)
    var seen := []
    for step in 3: # map, logbook, closed
        await press("full_map")
        await ticks(5)
        seen.append(game.haul_label.visible)
    check(seen==[false,false,true] and not game.full_map,"the map and the logbook cover the line (%s)" % [seen])
    await deliver_boat(route)
    var away := Vector2(boat.global_position.x,boat.global_position.z).distance_to(route["center"])
    check(away<1.0 and hauls.hud()=="ГРУЗ 100 %%  ·  Каменный брод  %d м" % roundi(away) and game.logbook.record("haul/boat")==0.0,"in the zone, not yet delivered (%s)" % hauls.hud())
    await seconds(1.6)
    check(game.logbook.record("haul/boat")==3.0,"1.6 s of standing deliver the boat (%.0f)" % game.logbook.record("haul/boat"))
    check(heard=="Доставлено: Лодка  ·  груз 100 %  ·  звёзд: 3 из 3","the delivery is announced (%s)" % [said])
    check(not hauls.improved and hauls.total_stars()==3,"the game takes the mark of a new record")
    var saved := ConfigFile.new()
    saved.load(PATH)
    check(saved.get_value("records","haul/boat",0.0)==3.0,"the record is on disk at once")
    check(hauls.hud()=="" and hauls.target()==null,"the finished haul has no line and no target")
    listen()
    await seconds(30.0)
    check(heard_of("Лодка").is_empty(),"30 s later there is no second message (%s)" % [said])

## The boat is delivered and still coupled in the zone.
func _return() -> void:
    rig.detach()
    await ticks(5)
    var left := boat.global_position
    listen()
    game._teleport(ground(Vector2(left.x-110.0,left.z),0.65),PI)
    await seconds(0.5)
    check(boat.global_position.distance_to(left)<0.1,"110 m away the boat still stands in the zone")
    game._teleport(ground(Vector2(left.x-130.0,left.z),0.65),PI)
    await seconds(0.5)
    check(rig.at_home(boat) and boat.global_position.distance_to(rig.homes[BOAT])<0.01 and boat.freeze and boat.global_basis.is_equal_approx(Basis.IDENTITY) and rig.legs[boat].visible,"130 m away it is back in its bay on its leg")
    check("Лодка вернулась на полигон" in said,"the way home is announced (%s)" % [said])
    await start()
    check(rig.attached==boat and hauls.hud().begins_with("ГРУЗ 100 %"),"a new coupling starts with 100 %% (%s)" % hauls.hud())

func _fewer_stars(route: Dictionary) -> void:
    hauls.care(BOAT).integrity = 75.0
    await deliver_boat(route)
    await seconds(1.6)
    check(heard=="Доставлено: Лодка  ·  груз 75 %  ·  звёзд: 2 из 3" and game.logbook.record("haul/boat")==3.0,"75 %% are two stars, the record stays (%s)" % [said])
    await home()
    hauls.care(BOAT).integrity = 89.6
    await deliver_boat(route)
    await seconds(1.6)
    check(heard=="Доставлено: Лодка  ·  груз 89 %  ·  звёзд: 2 из 3","89.6 %% are not shown as 90 (%s)" % [said])

## A new haul without the drive home.
func home() -> void:
    rig.detach()
    move(boat,rig.Layout.PARKS[BOAT],0.0)
    await ticks(5)
    await start()

func _left_in_the_field() -> void:
    await home()
    hauls.care(BOAT).integrity = 80.0
    await couple(boat,FIELD,YAW)
    check(hauls.hud().begins_with("ГРУЗ 80 %"),"the haul goes on in the field (%s)" % hauls.hud())
    await seconds(2.0)
    await press("trailer_hitch")
    await ticks(5)
    check(rig.attached==null and hauls.hud()=="" and hauls.target()==null and not game.haul_label.visible,"without the trailer there is no line")
    await quiet()
    listen()
    await press("trailer_hitch")
    await seconds(2.0)
    check(rig.attached==boat and hauls.hud().begins_with("ГРУЗ 80 %") and heard_of("Рейс").is_empty(),"coupled again it still has 80 %% (%s, %s)" % [hauls.hud(),said])
    # Real jolts: the body gets kicks upwards.
    for i in 6:
        boat.linear_velocity.y += 1.5
        await ticks(12)
    var left: float = hauls.care(BOAT).integrity
    check(left<80.0,"jolts take integrity away (%.1f)" % left)
    rig.detach()
    game._teleport(ground(FIELD+Vector2(0.0,-200.0),0.65),0.0)
    await seconds(1.0)
    check(not rig.at_home(boat) and hauls.care(BOAT).integrity==left,"a boat that is not delivered waits where it was left")

func _recovery(route: Dictionary) -> void:
    await home()
    await couple(boat,FIELD,YAW)
    hauls.care(BOAT).integrity = 80.0
    await quiet()
    listen()
    game._recover()
    check(rig.attached==null and hauls.care(BOAT).integrity==65.0,"recovery uncouples the boat and costs 15 (%.1f)" % hauls.care(BOAT).integrity)
    await quiet()
    check(said==(["Возврат к ближайшему безопасному месту","Груз пострадал: −15 %"] as Array[String]),"both messages are seen (%s)" % [said])
    game._recover()
    await ticks(5)
    check(hauls.care(BOAT).integrity==65.0,"recovery without the trailer costs nothing")
    await couple(boat,Vector2(boat.global_position.x,boat.global_position.z),YAW)
    check(hauls.hud().begins_with("ГРУЗ 65 %"),"after a new coupling the haul goes on (%s)" % hauls.hud())
    await seconds(2.0)
    check(hauls.hud().begins_with("ГРУЗ 65 %"),"teleport and coupling themselves cost nothing (%s)" % hauls.hud())
    await deliver_boat(route)
    await seconds(1.6)
    check(heard=="Доставлено: Лодка  ·  груз 65 %  ·  звёзд: 1 из 3","any delivery is a star (%s)" % [said])
    listen()
    game._recover()
    await quiet()
    check(heard_of("пострадал").is_empty() and hauls.care(BOAT).integrity==65.0,"recovery after the delivery costs nothing (%s)" % [said])
    # The restart key moves the van away from the trailer too.
    await home()
    await couple(boat,FIELD,YAW)
    hauls.care(BOAT).integrity = 80.0
    await quiet()
    listen()
    await press("new_run")
    check(game.free_mode and rig.attached==null and hauls.care(BOAT).integrity==65.0,"the restart in free roam costs 15 too (%.1f)" % hauls.care(BOAT).integrity)
    await quiet()
    check(said==(["Куда поедем?  ·  K открыть карту","Груз пострадал: −15 %"] as Array[String]),"and says so after its own message (%s)" % [said])
    await press("new_run")
    await ticks(5)
    check(hauls.care(BOAT).integrity==65.0,"a restart without the trailer costs nothing")
    for action in ["reset_car","new_run"]:
        await home()
        hauls.care(BOAT).integrity = 80.0
        await quiet()
        listen()
        await press(action)
        await quiet()
        check(heard_of("пострадал").is_empty() and rig.attached==null and hauls.care(BOAT).integrity==100.0,"%s with the boat still in its bay: no penalty, no message (%s)" % [action,said])

func _brought_home() -> void:
    await home()
    hauls.care(BOAT).integrity = 40.0
    rig.detach()
    await ticks(5)
    check(hauls.care(BOAT).integrity==100.0,"uncoupled in its bay the boat is whole again")
    await quiet()
    check(heard_of("вернулась").is_empty(),"nobody announces what the player did himself")
    await start()
    hauls.care(BOAT).integrity = 40.0
    await couple(boat,rig.Layout.PARKS[BOAT]+Vector2(0.0,8.0),0.0)
    rig.detach()
    await ticks(5)
    check(not rig.at_home(boat) and hauls.care(BOAT).integrity==40.0,"8 m from the bay is not home")

## Another trailer stands in the bay of the boat: the boat must not appear inside it.
func _bay_taken(route: Dictionary) -> void:
    await home()
    await deliver_boat(route)
    await seconds(1.6)
    rig.detach()
    var kart: RigidBody3D = rig.trailers[1]
    move(kart,rig.Layout.PARKS[BOAT]+Vector2(1.0,0.0),0.0)
    game._teleport(ground(Vector2(0.0,20.0),0.65),PI)
    await seconds(0.5)
    check(not rig.at_home(boat),"a bay with another trailer in it is not used")
    move(kart,rig.Layout.PARKS[1],0.0)
    await seconds(0.5)
    check(rig.at_home(boat),"the boat goes home once its bay is free")

## Each trailer in its own zone; then the van leaves and the trailer goes home.
func _every_route() -> void:
    rig.detach()
    game._teleport(ground(FIELD,0.65),0.0)
    await quiet()
    for route: Dictionary in Routes.TRAILER_ROUTES:
        var id: String = route["id"]
        var trailer: RigidBody3D = rig.trailers[route["kind"]]
        rig.park_home(trailer)
        await ticks(5)
        game.logbook._cfg.set_value("records","haul/"+id,0.0)
        await couple(trailer,route["center"],route["yaw"])
        check(hauls.target()==route["center"] and game.logbook.record("haul/"+id)==0.0,"%s: the haul leads to its zone" % id)
        await seconds(1.6)
        check(game.logbook.record("haul/"+id)==3.0,"%s: delivered with 3 stars (%.0f)" % [id,game.logbook.record("haul/"+id)])
        await seconds(1.4)
        check(heard_of("Доставлено: %s  ·" % route["title"]).size()==1 and heard_of("Рейс: %s → %s" % [route["title"],route["to"]]).size()==1,"%s: both messages name the cargo (%s)" % [id,said])
        check(not game.drift.active,"%s: 3 s in the zone do not open the drift kit" % id)
        rig.detach()
        game._teleport(ground(FIELD,0.65),0.0)
        await quiet()
        check(rig.at_home(trailer) and said.has(route["returned"]) and route["returned"].begins_with(route["title"]),"%s: back on the yard (%s)" % [id,said])

func _wrong_zone() -> void:
    var other: Dictionary = Routes.TRAILER_ROUTES.filter(func(r: Dictionary) -> bool: return r["id"]=="moto")[0]
    game.logbook._cfg.set_value("records","haul/boat",0.0)
    game.logbook._cfg.set_value("records","haul/moto",0.0)
    await couple(boat,other["center"],other["yaw"])
    await seconds(3.0)
    check(in_play() and heard_of("Доставлено").is_empty() and game.logbook.record("haul/boat")==0.0 and game.logbook.record("haul/moto")==0.0,"the boat in the zone of the motorbike is not delivered (%s)" % [said])
    for id in ["boat","moto"]:
        game.logbook._cfg.set_value("records","haul/"+id,3.0)

## A route with a hint says it right after its call, once; the hint goes with the haul.
func _hints() -> void:
    for route: Dictionary in Routes.TRAILER_ROUTES:
        var trailer: RigidBody3D = rig.trailers[route["kind"]]
        rig.detach()
        rig.park_home(trailer)
        await ticks(5)
        await couple(trailer,FIELD,YAW)
        await seconds(6.0)
        var told: Array[String] = [hauls._call(hauls._coupled)]
        if route["id"]=="kart":
            told.append("В карьер с прицепом — в объезд с юга, дороги через кромку круты")
        check(said==told,"%s: %d message(s) at the start (%s)" % [route["id"],told.size(),said])
    var kart: RigidBody3D = rig.trailers[1]
    var zone: Dictionary = Routes.TRAILER_ROUTES[1]
    for ending in ["uncoupled","delivered","timed run"]:
        rig.detach()
        rig.park_home(kart)
        await ticks(5)
        game.message.text = "" # the same call twice in a row is heard twice
        if ending=="delivered":
            await couple(kart,zone["center"],zone["yaw"])
        else:
            await couple(kart,FIELD,YAW)
        if ending=="uncoupled":
            rig.detach()
        elif ending=="timed run":
            game._new_run()
        await seconds(6.0)
        check(heard_of("Рейс").size()==1 and heard_of("объезд").is_empty() and heard_of("Доставлено").size()==int(ending=="delivered"),"%s: the waiting hint goes with the haul (%s)" % [ending,said])
    game._open_world()
    rig.park_home(kart)
    game.logbook._cfg.set_value("records","haul/kart",3.0)
    await quiet()

## The queue is shared: a call that lost its sense goes, and the trials do not drop what the hauls say.
func _messages() -> void:
    await line_up(boat,rig.Layout.PARKS[BOAT],0.0)
    await quiet()
    game.notices.hold(1.0)
    listen()
    rig._connect_hitch(boat)
    await ticks(10)
    rig.detach()
    await seconds(1.5)
    check(heard_of("Рейс").is_empty(),"no call to a haul that is already off (%s)" % [said])
    await start()
    await couple(boat,FIELD,YAW) # away from its bay a recovery costs something
    await quiet()
    game.notices.hold(1.0)
    listen()
    game.notices.push("Доставлено: проверка")
    game.trials._say("Занос: проверка")
    var shark := Node3D.new()
    game.taxi.passenger = shark # a passenger on board: the trials pause, the haul does not
    await seconds(4.0)
    check(said==(["Доставлено: проверка"] as Array[String]),"boarding takes back what the trials say, not a delivery (%s)" % [said])
    game.notices.hold(1.0)
    listen()
    hauls.rescued()
    await quiet()
    check("Груз пострадал: −15 %" in said and in_play(),"with a passenger the haul goes on and is heard (%s)" % [said])
    game.taxi.passenger = null
    shark.free()

## The boat takes part in the bay trial while its haul runs, and coming home by itself is not an approach.
func _with_trials() -> void:
    var bay := Vector2(rig.Layout.REVERSE_BAYS_X[1],400.0)
    await home()
    await couple(boat,bay,PI)
    await seconds(1.5)
    check(game.logbook.record("bay/2")==3.0 and heard_of("Лодка в боксе").size()==1 and in_play(),"the bay trial counts during a haul (%s)" % [said])
    check(game.hint.text.contains("Лодка"),"the hint line keeps the tow status (%s)" % game.hint.text)
    hauls.care(BOAT).integrity = 95.0
    rig.detach()
    await ticks(5)
    game.logbook._cfg.set_value("records","bay/2",0.0)
    rig.park_home(boat)
    await ticks(5)
    await start()
    await seconds(3.0)
    check(rig.attached==boat and game.logbook.record("bay/2")==0.0 and heard_of("в боксе").is_empty() and game.trials.bay_hint()=="","the way home gives no result in the bays (%s)" % [said])
    await couple(boat,bay,PI)
    await seconds(1.5)
    check(game.logbook.record("bay/2")==3.0,"and the next approach counts again")
    # The drift pad opens the kit of the van with a trailer behind it too.
    await couple(boat,Vector2(290.0,175.0),0.0)
    await seconds(3.0)
    check(game.drift.active and in_play(),"on the drift pad the haul goes on")
    for i in 240:
        game.trials.slide.step(1.0/120.0,10.0,30.0,true)
    await seconds(1.5)
    check(heard_of("Занос: 200").size()==1 and in_play(),"a slide there still has its result (%s)" % [said])

func _timed_run() -> void:
    await home()
    check(in_play(),"a haul runs before the timed run")
    game.notices.hold(1.0)
    game.notices.push("Доставлено: проверка")
    listen()
    game._new_run()
    await ticks(5)
    check(not game.free_mode and rig.attached==null and hauls.hud()=="" and hauls.target()==null and not game.haul_label.visible,"a timed run has no line and no target")
    await line_up(boat,rig.Layout.PARKS[BOAT],0.0)
    # The run sends a van this far from the route back every frame, so the coupling lives for one step.
    rig._connect_hitch(boat)
    hauls.step(1.0/120.0,game.free_mode,false)
    check(hauls.hud()=="" and hauls.target()==null,"coupling in a timed run starts nothing")
    rig.detach()
    await quiet()
    check(heard_of("Рейс").is_empty() and heard_of("проверка").is_empty(),"and no message of a haul comes out (%s)" % [said])
    game._open_world()
    Input.action_release("Brakes")

func _journal() -> void:
    var section: Dictionary = hauls.section()
    check(section["title"]=="РЕЙСЫ" and section["of"]==15 and section["rows"]==[["Мотоцикл → Станция Тихая",3],["Кросскарт → Белый карьер",3],["Лодка → Каменный брод",3],["Спорткар → Дрифт-полигон",3]] and section["stars"]==12,"the section of the logbook (%s)" % [section])
    game.logbook._cfg.set_value("records","haul/boat",16.0)
    check(hauls.total_stars()==12,"a haul never has more than three stars")
    game.logbook._cfg.set_value("records","haul/boat",3.0)
    game._show_map(true,1)
    check(game.journal.sections.map(func(part: Dictionary) -> String: return part["title"])==["ИСПЫТАНИЯ","РЕЙСЫ"],"the page shows both sections")
    game._show_map(false)
