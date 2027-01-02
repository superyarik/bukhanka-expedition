extends SceneTree
## Cargo hauls in the game: the unloading zones, the start by coupling, delivery and its stars, the integrity
## that belongs to the trailer, recovery, the way home, the gifts on the flatbed 8×8, and the modes in which nothing
## runs.
const DriftLayout = preload("res://drift_layout.gd")
const Care = preload("res://cargo_care.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const PATH := "user://logbook-test.cfg"
const BOAT := 2
const FIELD := Vector2(236.0,378.0) # open asphalt of the trailer yard, off the bays and the parking places
const FLATBED := 1
const GIFTS_CALL := "Подарки в кузове: развези по трём домам Северного  ·  "
const FLOWN := "Подарки по воздуху: за аккуратность звёзд не будет"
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
    Engine.max_fps = 0 # the phone settings hold the test back to 60 steps per second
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
    await _on_its_side()
    await _recovery(route)
    await _recovery_under_way()
    await _brought_home()
    await _bay_taken(route)
    await _every_route()
    await _wrong_zone()
    await _hints()
    await _messages()
    await _with_trials()
    await _timed_run()
    _stops()
    await _gift_delivery()
    await _gift_flight()
    await _gift_swap()
    await _gift_recovery()
    await _gifts_and_boat(route)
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
    var materials := {}
    var looks := {}
    for part: MeshInstance3D in hauls.find_children("*","MeshInstance3D",true,false):
        var material := part.material_override as StandardMaterial3D
        materials[material] = true
        looks[[material.albedo_color,material.roughness,material.cull_mode]] = true
    check(looks.size()==3 and materials.size()<=looks.size(),"all zones share their materials (%d for %d looks)" % [materials.size(),looks.size()])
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
    for step in 4: # map, logbook, routes, closed
        await press("full_map")
        await ticks(5)
        seen.append(game.haul_label.visible)
    check(seen==[false,false,false,true] and not game.full_map,"the map and both pages of the logbook cover the line (%s)" % [seen])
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

## The boat lies on its side, its axle at `at`.
func tip(at: Vector2) -> void:
    boat.global_transform = Transform3D(Basis(Vector3.UP,YAW)*Basis(Vector3.BACK,PI*0.5),ground(at,0.7))
    PhysicsServer3D.body_set_state(boat.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,boat.global_transform)

## Nobody can tow a trailer that lies on its side: once the van has left, it goes home and the haul can start anew.
func _on_its_side() -> void:
    await home()
    await couple(boat,FIELD,YAW)
    hauls.care(BOAT).integrity = 40.0
    # Still coupled: the step alone, without physics, sees it far from the van.
    var towed := boat.global_transform
    tip(FIELD+Vector2(0.0,-130.0))
    var tipped := boat.global_transform
    hauls.step(1.0/120.0,true,false)
    check(rig.attached==boat and boat.global_transform.is_equal_approx(tipped) and in_play(),"on its side but coupled, the boat is not taken away")
    boat.global_transform = towed
    PhysicsServer3D.body_set_state(boat.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,towed)
    rig.detach()
    hauls.care(BOAT).integrity = 40.0
    await quiet()
    listen()
    move(boat,FIELD,YAW)
    var left := boat.global_position
    game._teleport(ground(FIELD+Vector2(0.0,-130.0),0.65),0.0)
    await seconds(1.0)
    check(boat.global_position.distance_to(left)<0.1 and hauls.care(BOAT).integrity==40.0 and heard_of("вернулась").is_empty(),"upright and 130 m away it stays in transit where it was")
    game._teleport(ground(FIELD+Vector2(0.0,-50.0),0.65),0.0)
    tip(FIELD)
    left = boat.global_position
    await seconds(1.0)
    check(boat.global_basis.y.y<Care.TIPPED_UP and boat.global_position.distance_to(left)<0.1 and hauls.care(BOAT).integrity==40.0,"on its side and 50 m away it stays")
    game._teleport(ground(FIELD+Vector2(0.0,-130.0),0.65),0.0)
    await seconds(1.0)
    check(rig.at_home(boat) and boat.global_basis.is_equal_approx(Basis.IDENTITY) and hauls.care(BOAT).integrity==100.0,"on its side and 130 m away it goes home, upright and whole")
    check("Лодка вернулась на полигон" in said,"and that is announced (%s)" % [said])
    game.message.text = ""
    await start()
    check(rig.attached==boat and hauls.hud().begins_with("ГРУЗ 100 %") and heard_of("Рейс: Лодка").size()==1,"a new haul starts with 100 %% (%s, %s)" % [hauls.hud(),said])

## R on the move: the trailer had come to where the van is brought back, and the van stood in it. Now both stand as they
## did there, and the van drives off or takes the trailer again at once.
func _recovery_under_way() -> void:
    for variant: int in [-1,0]:
        var who := "the van" if variant<0 else "the 8x8"
        if variant>=0:
            game._set_eight_variant(variant)
        for again: bool in [false,true]:
            await home()
            await couple(boat,FIELD,YAW)
            Input.action_release("Brakes")
            Input.action_press("Throttle")
            var frames := 0
            while frames<20*120 and (frames<360 or Vector2(car.global_position.x-game.last_safe.x,car.global_position.z-game.last_safe.z).length()<6.0):
                await physics_frame
                frames += 1
            Input.action_release("Throttle")
            check(rig.attached==boat and frames<20*120,"%s tows the boat and is 6 m past the place of R" % who)
            await press("reset_car")
            Input.action_press("Brakes")
            await seconds(1.0)
            var gap: Vector3 = rig.tongue(boat)-rig.ball()
            check(rig.attached==null and boat.global_basis.y.y>0.95 and car.global_basis.y.y>0.95 and Vector2(gap.x,gap.z).length()<0.9,"%s: R puts the boat behind it, its drawbar %.2f m from the ball" % [who,Vector2(gap.x,gap.z).length()])
            Input.action_release("Brakes")
            if again:
                await press("trailer_hitch")
                await ticks(5)
                check(rig.attached==boat,"%s takes it again without driving" % who)
                rig.detach()
                continue
            var from := car.global_position
            Input.action_press("Throttle")
            await seconds(4.0)
            Input.action_release("Throttle")
            check(car.global_position.distance_to(from)>4.0,"%s drives off: %.1f m in 4 s" % [who,car.global_position.distance_to(from)])
        if variant>=0:
            game._set_eight_variant(-1)
    Input.action_press("Brakes")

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

## A place `metres` from the zone, towards the middle of the map.
func short_of(route: Dictionary, metres: float) -> Vector2:
    var center: Vector2 = route["center"]
    return center-center.normalized()*metres

## Couples the trailer `metres` from its zone; `said` then has what the next 3 s brought.
func approach(route: Dictionary, metres: float) -> void:
    game.message.text = "" # the same text twice in a row is heard twice
    await couple(rig.trailers[route["kind"]],short_of(route,metres),YAW)
    await seconds(3.0)

## A route with a hint says it right after its call and once more near the zone; the hint goes with the haul.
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
        await approach(route,310.0)
        check(said.is_empty(),"%s: nothing 310 m from the zone (%s)" % [route["id"],said])
        game._recover() # the approach is still to come
        await approach(route,290.0)
        check(said==told.slice(1),"%s: %d message(s) 290 m from the zone (%s)" % [route["id"],told.size()-1,said])
        await approach(route,310.0)
        await approach(route,290.0)
        check(said.is_empty(),"%s: no message when it comes back (%s)" % [route["id"],said])
    var kart: RigidBody3D = rig.trailers[1]
    var zone: Dictionary = Routes.TRAILER_ROUTES[1]
    rig.detach()
    rig.park_home(kart)
    await ticks(5)
    await couple(kart,FIELD,YAW)
    await seconds(6.0)
    game.message.text = ""
    await line_up(kart,short_of(zone,290.0),YAW)
    await quiet()
    game.notices.hold(1.0)
    listen()
    rig._connect_hitch(kart)
    await ticks(10)
    var waiting: int = game.notices._messages.count(zone["hint"])
    rig.detach()
    await seconds(3.0)
    check(waiting==1 and heard_of("объезд").is_empty(),"a new haul has its hint near the zone too, and it goes with the haul (%d, %s)" % [waiting,said])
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
    # E and R one after the other, before the next step of the hauls.
    await home()
    await couple(boat,FIELD,YAW)
    hauls.care(BOAT).integrity = 80.0
    game._new_run()
    game._recover()
    check(hauls.care(BOAT).integrity==80.0,"R right after the start of a timed run costs the boat nothing (%.1f)" % hauls.care(BOAT).integrity)
    hauls.care(BOAT).integrity = 80.0
    rig._connect_hitch(boat)
    hauls.step(1.0/120.0,game.free_mode,false)
    hauls.rescued()
    check(hauls.care(BOAT).integrity==80.0,"nor does it with the boat coupled in the timed run (%.1f)" % hauls.care(BOAT).integrity)
    rig.detach()
    game._open_world()
    Input.action_release("Brakes")

func _stops() -> void:
    var stops: Array = Routes.GIFT_STOPS
    var size: Vector2 = Routes.GIFT_ZONE_SIZE
    check(stops.size()==3 and size==Vector2(5.0,9.0),"three stops of 5×9 m")
    var space := game.get_world_3d().direct_space_state
    var rings: Array = stops.map(func(s: Dictionary) -> PackedVector2Array: return Routes.corners(s["center"],s["yaw"],size))
    for n in stops.size():
        var center: Vector2 = stops[n]["center"]
        var yaw: float = stops[n]["yaw"]
        var off := 0
        var blocked := 0
        for i in 11:
            for j in 19:
                var p := center+Vector2((i/10.0-0.5)*size.x,(j/18.0-0.5)*size.y).rotated(-yaw)
                off += int(not game.course.town_asphalt(p.x,p.y))
                var level: float = game.course.sample(p.x,p.y)
                var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x,level+30.0,p.y),Vector3(p.x,level-5.0,p.y),0xFFFFFFFF,[car.get_rid()]))
                blocked += int(hit.is_empty() or absf(hit["position"].y-level)>0.3)
        check(off==0 and blocked==0,"stop %d: all asphalt, nothing stands on it (%d, %d)" % [n+1,off,blocked])
        # The asphalt of the town lies above `sample`, and its dashed line above the asphalt.
        var least := INF
        for i in 4:
            for step in 32:
                var p: Vector2 = rings[n][i].lerp(rings[n][(i+1)%4],step/32.0)
                var level: float = game.course.sample(p.x,p.y)
                var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x,level+30.0,p.y),Vector3(p.x,level-5.0,p.y),0xFFFFFFFF,[car.get_rid()]))
                least = minf(least,level+hauls.STREET_LIFT-hit["position"].y if not hit.is_empty() else -INF)
        check(least>=0.03,"stop %d: the outline lies %.3f m above the asphalt" % [n+1,least])
        var pile: Vector2 = stops[n]["pile"]
        var level: float = game.course.sample(pile.x,pile.y)
        var blocked_pile := PhysicsShapeQueryParameters3D.new()
        var shape := BoxShape3D.new()
        shape.size = Vector3(2.0,0.4,0.7)
        blocked_pile.shape = shape
        blocked_pile.transform = Transform3D(Basis(Vector3.UP,yaw-PI*0.5),Vector3(pile.x,level+0.5,pile.y))
        check(not game.course.town_asphalt(pile.x,pile.y) and not Routes.inside(center,yaw,size,pile) and space.intersect_shape(blocked_pile).is_empty(),"stop %d: the pile stands clear of the road and of the walls" % [n+1])
        # A wall of a house right behind the pile.
        var away := (pile-center).rotated(yaw)
        var wall := Vector2(signf(away.x)*3.0,0.0).rotated(-yaw)
        var behind := PhysicsRayQueryParameters3D.create(Vector3(pile.x,level+1.0,pile.y),Vector3(pile.x+wall.x,level+1.0,pile.y+wall.y))
        check(not space.intersect_ray(behind).is_empty() and pile.distance_to(center)<16.0,"stop %d: the pile stands at a house, %.1f m from the stop" % [n+1,pile.distance_to(center)])
    var shared := 0
    for route: Dictionary in Routes.TRAILER_ROUTES:
        rings.append(Routes.corners(route["center"],route["yaw"],Routes.ZONE_SIZE))
    for i in rings.size():
        for j in i:
            shared += Geometry2D.intersect_polygons(rings[i],rings[j]).size()
    check(shared==0,"stops and zones do not overlap")
    check(hauls.find_children("*","CollisionObject3D",true,false).is_empty(),"paint, signs and piles have no collision")
    check(hauls.find_children("*","Label3D",true,false).filter(func(l: Label3D) -> bool: return l.text=="ПОДАРКИ").size()==6,"three signs, readable from both sides")

func boxes() -> int:
    var pile := game.big_body_art[FLATBED].find_child("NewYearGifts",true,false) as Node3D
    return pile.get_meta("box_sizes").size() if pile.visible else 0

## A new gift run. The swap in the hangar is one call, so the test makes it where the van stands.
func load_gifts() -> void:
    rig.detach()
    game._set_eight_variant(-1)
    game._teleport(ground(FIELD,0.65),0.0)
    await quiet()
    game.message.text = ""
    listen()
    game._set_eight_variant(FLATBED)
    game._teleport(ground(FIELD,0.68),0.0)
    await ticks(2)

## The flatbed appears on the stop. The game announces its own teleports to the cargo, so the test does it too.
func stand(stop: Dictionary, s: float) -> void:
    game._teleport(ground(stop["center"],0.72),stop["yaw"]+PI)
    hauls.gift_care.skip(Care.SETTLE)
    Input.action_press("Brakes")
    await seconds(s)

func at_stops() -> void:
    for stop: Dictionary in Routes.GIFT_STOPS:
        await stand(stop,3.0)
    await quiet()

func piles_seen() -> Array:
    return hauls.find_children("NewYearGifts*","MeshInstance3D",true,false).filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())

func _gift_delivery() -> void:
    var stops: Array = Routes.GIFT_STOPS
    rig.detach()
    for trailer: RigidBody3D in rig.trailers: # the tests before left some of them in the field
        rig.park_home(trailer)
    game._set_eight_variant(0)
    await seconds(3.0)
    check(hauls.hud()=="" and hauls.target()==null and heard_of("Подарки").is_empty(),"the 8×8 van starts no gift run")
    await load_gifts()
    await seconds(3.0)
    check(said==([GIFTS_CALL+("цель — на карте" if game.touch_ui else "K — карта")] as Array[String]),"the flatbed starts it (%s)" % [said])
    var from := Vector2(car.global_position.x,car.global_position.z)
    var near: Array = stops.map(func(s: Dictionary) -> float: return from.distance_to(s["center"]))
    check(in_play() and hauls.hud()=="ГРУЗ 100 %%  ·  Посёлок Северный  %d м" % roundi(near.min()) and boxes()==9,"nine boxes and the cargo line (%s)" % hauls.hud())
    check(hauls.target()==stops[near.find(near.min())]["center"],"the target is the nearest stop")
    var first: Dictionary = stops[0]
    listen()
    await stand(first,0.0)
    var still := 0 # frames without a move; the drop onto the road takes a moment
    for i in 600:
        await ticks(1)
        if boxes()!=9:
            break
        still = still+1 if car.linear_velocity.length()<hauls.STOP_SPEED else 0
    check(absf(still/120.0-2.0)<0.1,"2 s of standing deliver the first gifts (%.2f)" % (still/120.0))
    await ticks(2)
    check(boxes()==6 and hauls.piles.size()==1 and heard=="Подарки доставлены: 1 из 3","six boxes are left (%d, %s)" % [boxes(),said])
    var pile := piles_seen()[0] as MeshInstance3D
    var box := pile.global_transform*pile.get_aabb()
    var middle := box.get_center()
    check(pile.get_meta("box_sizes").size()==3 and Vector2(middle.x,middle.z).distance_to(first["pile"])<0.05 and absf(box.position.y-game.course.sample(middle.x,middle.z))<0.02,"three boxes stand on the ground at the house (%s)" % box)
    if MobileQuality.wanted(): # run with `-- --mobile-quality`
        # A box like the pile that was there when the phone settings were applied.
        var twin := pile.duplicate() as MeshInstance3D
        twin.visibility_range_end = 0.0
        pile.get_parent().add_child(twin)
        MobileQuality.limit_far_props(pile.get_parent(),[pile])
        check(twin.visibility_range_end>0.0 and pile.visibility_range_end==twin.visibility_range_end,"the pile is drawn as far as other small things on a phone (%.1f m, %.1f m)" % [pile.visibility_range_end,twin.visibility_range_end])
        twin.free()
    else:
        check(pile.visibility_range_end==0.0,"on a desktop the pile is drawn at any distance (%.1f m)" % pile.visibility_range_end)
    var next: Variant = hauls.target()
    check(next!=null and next!=first["center"],"the target moves on")
    await seconds(5.0)
    check(boxes()==6 and hauls.piles.size()==1 and heard_of("доставлены").size()==1 and hauls.target()==next,"standing there longer changes nothing")
    await stand(first,3.0)
    check(boxes()==6 and hauls.piles.size()==1 and heard_of("доставлены").size()==1,"and neither does a second visit")
    await stand(stops[1],3.0)
    check(boxes()==3 and hauls.piles.size()==2 and hauls.target()==stops[2]["center"] and heard=="Подарки доставлены: 2 из 3","the second house (%s)" % [said])
    check(game.logbook.record("haul/gifts")==0.0,"no record before the last house")
    await stand(stops[2],3.0)
    check(boxes()==0 and hauls.piles.size()==3 and game.logbook.record("haul/gifts")==3.0,"the third house: the flatbed is empty, 3 stars (%.0f)" % game.logbook.record("haul/gifts"))
    check(heard=="Все подарки доставлены  ·  груз 100 %  ·  звёзд: 3 из 3" and not hauls.improved,"the result (%s)" % [said])
    check(hauls.hud()=="" and hauls.target()==null and heard_of("3 из 3").size()==1,"the run is over")
    listen()
    await stand(first,3.0)
    game._recover()
    await seconds(3.0)
    check(hauls.piles.size()==3 and heard_of("одарки").is_empty() and heard_of("пострадал").is_empty(),"after it nothing more happens, the gifts stay at the houses (%s)" % [said])

func _gift_flight() -> void:
    await load_gifts()
    check(boxes()==9 and hauls.piles.is_empty() and piles_seen().is_empty() and hauls.hud().begins_with("ГРУЗ 100 %"),"a new run starts from nine boxes and without piles")
    await seconds(3.0)
    hauls.gift_care.integrity = 95.0
    listen()
    # A stop from the air does not count.
    game._teleport(ground(Routes.GIFT_STOPS[0]["center"],0.72),0.0)
    hauls.gift_care.skip(Care.SETTLE)
    await ticks(60)
    game.flight.start()
    await seconds(5.0)
    check(game.flight.active and boxes()==9 and in_play(),"hovering over a stop delivers nothing")
    game._teleport(ground(FIELD,0.68),0.0)
    hauls.gift_care.skip(Care.SETTLE)
    await seconds(1.0)
    # Two flights with real landings, one message.
    for lap in 2:
        check(game.flight.can_start(),"flight %d can start" % (lap+1))
        await press("toggle_flight")
        await seconds(3.5)
        check(game.flight.active and game.flight.altitude()>2.0,"flight %d" % (lap+1))
        await press("toggle_flight")
        for i in 40:
            if not game.flight.active:
                break
            await seconds(0.5)
        check(not game.flight.active,"landing %d" % (lap+1))
        await seconds(2.0)
    check(hauls.gift_care.integrity==95.0,"flights, landings and the touchdown cost nothing (%.1f)" % hauls.gift_care.integrity)
    check(heard_of(FLOWN).size()==1,"one word about the flight (%s)" % [said])
    game.logbook._cfg.set_value("records","haul/gifts",2.0)
    listen()
    await at_stops()
    check(heard=="Все подарки доставлены  ·  груз 95 %  ·  звёзд: 1 из 3" and game.logbook.record("haul/gifts")==2.0,"one star after a flight, the record stays (%s)" % [said])
    game.logbook._cfg.set_value("records","haul/gifts",3.0)
    # The warning belongs to its run.
    await load_gifts()
    await seconds(3.0)
    await at_stops()
    check(heard.ends_with("звёзд: 3 из 3") and heard_of(FLOWN).is_empty(),"the next run may have three stars again (%s)" % [said])

func _gift_swap() -> void:
    await load_gifts()
    await seconds(3.0)
    await stand(Routes.GIFT_STOPS[0],3.0)
    check(hauls.piles.size()==1,"one stop before the swap")
    await quiet()
    game.notices.hold(1.0)
    listen()
    hauls.rescued() # its message still waits when the run is over
    game._set_eight_variant(-1)
    await ticks(2)
    check(hauls.hud()=="" and hauls.target()==null and not game.haul_label.visible and hauls.piles.is_empty() and piles_seen().is_empty(),"another vehicle ends the run, no pile stays")
    await seconds(3.0)
    check(heard_of("одарки").is_empty() and heard_of("пострадал").is_empty(),"without a word (%s)" % [said])
    await load_gifts()
    check(boxes()==9 and hauls.hud().begins_with("ГРУЗ 100 %"),"back on the flatbed: nine whole boxes")
    game._set_eight_variant(0)
    await seconds(3.0)
    check(hauls.hud()=="" and heard_of("Подарки").is_empty(),"a call that still waits goes with the run (%s)" % [said])
    await load_gifts()
    game._new_run()
    await seconds(3.0)
    check(hauls.hud()=="" and hauls.target()==null and heard_of("Подарки").is_empty(),"a timed run ends it too (%s)" % [said])
    game._open_world()

func _gift_recovery() -> void:
    await load_gifts()
    await seconds(3.0)
    hauls.gift_care.integrity = 90.0
    listen()
    await press("reset_car")
    await seconds(4.0)
    check(hauls.gift_care.integrity==75.0,"R costs 15, the teleport and the drop nothing (%.1f)" % hauls.gift_care.integrity)
    check(said==(["Возврат к ближайшему безопасному месту","Груз пострадал: −15 %"] as Array[String]) and boxes()==9,"and both messages are seen (%s)" % [said])
    # Real jolts: the body gets kicks upwards.
    for i in 6:
        car.linear_velocity.y += 1.5
        await ticks(12)
    check(hauls.gift_care.integrity<75.0,"jolts take integrity away (%.1f)" % hauls.gift_care.integrity)
    await seconds(1.0)
    hauls.gift_care.integrity = 75.0
    listen()
    await at_stops()
    check(heard=="Все подарки доставлены  ·  груз 75 %  ·  звёзд: 2 из 3","75 %% are two stars (%s)" % [said])
    # N leaves the flatbed: the run is over, there is nothing to pay for.
    await load_gifts()
    await seconds(3.0)
    listen()
    await press("new_run")
    await seconds(4.0)
    check(car.eight_by_eight_variant==-1 and hauls.hud()=="" and said==(["Куда поедем?  ·  K открыть карту"] as Array[String]),"N ends the run without a word about the cargo (%s)" % [said])

## The flatbed tows too: both hauls run, the line and the target belong to the trailer.
func _gifts_and_boat(route: Dictionary) -> void:
    rig.detach()
    rig.park_home(boat)
    await load_gifts()
    await seconds(3.0)
    for id in ["boat","gifts"]:
        game.logbook._cfg.set_value("records","haul/"+id,0.0)
    await couple(boat,FIELD,YAW)
    check(rig.attached==boat and hauls.hud().contains("Каменный брод") and hauls.target()==route["center"],"line and target of the boat (%s)" % hauls.hud())
    await seconds(3.0)
    hauls.care(BOAT).integrity = 90.0
    hauls.gift_care.integrity = 90.0
    listen()
    hauls.rescued()
    await seconds(6.0)
    check(hauls.care(BOAT).integrity==75.0 and hauls.gift_care.integrity==75.0 and heard_of("пострадал").size()==1,"a recovery costs both cargoes 15, one message (%s)" % [said])
    # N with both: the gifts end silently, but the boat has paid and that is said.
    rig.detach()
    await ticks(5)
    game._recover()
    await seconds(6.0)
    await couple(boat,FIELD,YAW)
    await quiet()
    listen()
    await press("new_run")
    await seconds(6.0)
    check(hauls.care(BOAT).integrity==60.0 and heard_of("пострадал").size()==1 and car.eight_by_eight_variant==-1,"N with both: the penalty of the boat is still heard (%.1f, %s)" % [hauls.care(BOAT).integrity,said])
    await load_gifts()
    await seconds(3.0)
    await couple(boat,FIELD,YAW)
    var stop: Dictionary = Routes.GIFT_STOPS[0]
    # The flatbed stands on the stop with the boat behind it.
    var way := Vector2(sin(stop["yaw"]),cos(stop["yaw"]))
    await couple(boat,stop["center"]-way*(rig.LENGTHS[BOAT]+rig.hitch_offset().z),stop["yaw"])
    hauls.gift_care.skip(Care.SETTLE)
    await seconds(3.0)
    check(rig.attached==boat and boxes()==6 and hauls.target()==route["center"],"a stop with the trailer counts (%d boxes)" % boxes())
    await couple(boat,route["center"],route["yaw"])
    await seconds(2.0)
    check(game.logbook.record("haul/boat")>=1.0 and hauls.hud().contains("Посёлок Северный") and hauls.target()!=route["center"] and hauls.target()!=stop["center"],"the boat is delivered, then the line is for the gifts (%s)" % hauls.hud())
    rig.detach()
    hauls.gift_care.integrity = 100.0
    await stand(Routes.GIFT_STOPS[1],3.0)
    await stand(Routes.GIFT_STOPS[2],3.0)
    check(game.logbook.record("haul/gifts")==3.0,"both hauls are delivered (%.0f)" % game.logbook.record("haul/gifts"))
    game._set_eight_variant(-1)
    Input.action_release("Brakes")
    game.logbook._cfg.set_value("records","haul/boat",3.0)

func _journal() -> void:
    var section: Dictionary = hauls.section()
    check(section["title"]=="РЕЙСЫ" and section["of"]==15 and section["rows"]==[["Мотоцикл → Станция Тихая",3],["Кросскарт → Белый карьер",3],["Лодка → Каменный брод",3],["Спорткар → Дрифт-полигон",3],["Подарки → Посёлок Северный",3]] and section["stars"]==15,"the section of the logbook (%s)" % [section])
    game.logbook._cfg.set_value("records","haul/boat",16.0)
    check(hauls.total_stars()==15,"a haul never has more than three stars")
    game.logbook._cfg.set_value("records","haul/boat",3.0)
    game._show_map(true,1)
    check(game.journal.sections.map(func(part: Dictionary) -> String: return part["title"])==["ИСПЫТАНИЯ","РЕЙСЫ"],"the page shows both sections")
    game._show_map(false)
