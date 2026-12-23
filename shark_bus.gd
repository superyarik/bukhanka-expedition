extends Node3D
## The shark bus: an optional lap over the stops of a route, graded by comfort and not by time. Stopping with the
## right side to a sign starts it; back at the same stop it ends. This node ties the rules (bus_run.gd) to the sharks
## (bus_sharks.gd), moves the door, words the lines and the messages and keeps the records.
##
## setup(course, car, body, hinge, book, notices, touch)  `hinge` is that of SharkTaxi: one door for both.
## step(dt, available, towing)  once per physics frame. `available`: free roam, the ordinary van, on the ground, no
##                    taxi. Anything else, or a trailer, takes a running lap off silently.
## set_route(number)  the van decides the route: at the start of the game and after a swap in a garage. Its stops get the
##                    sharks and the plate behind the windscreen its number. During a lap it changes nothing.
## active() -> bool   a lap runs, up to the moment the door is shut at the last stop.
## locked() -> bool   the door is open: the game holds the pedals.
## leave()            the player gives the lap up. Not while the door is open: the game asks to wait.
## rescued()          before a recovery moves the van: an open exchange ends at once, the comfort pays.
## teleported()       from every teleport, before the van moves: an open exchange ends at once, the jump is no jolt.
## hud() -> String    for the hint line, or "".      status() -> String  the line under the messages, or "".
## elsewhere() -> bool  no lap, and no stop of this route is near: hud() can only name the routes of another stop, and
##                    any line of a trailer comes before that.
## target() -> Variant  `park` of the next stop, or null.
## map_state() -> Dictionary  for both maps, {} while `available` is false, a trailer changes nothing: "line" (closed), "stops" (their `park`),
##                    "color" (of the van), "next" (target()) and "done": how many points of the line are behind. During a lap the
##                    line begins at the start, and the last point behind is at the last served stop. The same object until something of it changes.
## pages() -> Array   the four routes and their records as they are in the logbook, for bus_page.gd.
## Fields: route (set_route changes it); improved (a new record, the game reads and clears it); seed (a test sets it
## before a lap: the queues repeat). Every lap has queues of its own.
##
## A stop is served once per standing: `_served` is let go only when the van is more than REARM away. That is also what
## keeps the start of a lap from being its end at once. Before the second stop of a lap a teleport takes hold of the
## start again, wherever it leads: a recovery may put the van on the approach to it. Then the van has to drive REARM
## away from it. Without a lap a served stop calls nobody and shows no queue.
const Routes := preload("res://bus_routes.gd")
const Run := preload("res://bus_run.gd")
const StopArt := preload("res://bus_stop_art.gd")
const Sharks := preload("res://bus_sharks.gd")
const Plate := preload("res://bus_plate.gd")
const Care := preload("res://cargo_care.gd")
const Fleet := preload("res://garage_fleet.gd")
const MobileQuality := preload("res://mobile_quality.gd")
const COMFORT := {"a0":6.0,"gain":3.0,"a0_flat":4.0,"gain_flat":4.0} # for cargo_care.gd; calibrated, see bus_routes.gd
# The rule of standing at a stop and the door are those of SharkTaxi.
const NEAR := 4.65 # m from `park`
const STOP_SPEED := 0.67
const REARM := 11.0
const OPEN_ANGLE := 1.24
const OPEN_TIME := 0.5 # s, also to shut it
const HINT_REACH := 20.0
const QUEUE_REACH := 120.0
const CALM_AFTER_DOOR := 0.5 # s without comfort after the door
const TIMEOUT := 240.0 # s without a stop
const JOLT := 2.0 # % lost in JOLT_TIME throw the passengers up
const JOLT_TIME := 0.3
const BUILD_FRAME := 3 # the drawn ground can be measured from here on
const UNKNOWN := -2

var route := 1
var improved := false
var phone := MobileQuality.wanted() # a test sets it before the signs are built
var seed := 0:
    set(value):
        seed = value
        _laps = 0
        if not active():
            _fresh_queues()
var run := Run.new()
var care := Care.new()
var sharks: Node3D
var ground: Callable # (x, z) -> height
var _course: Node3D
var _car: RigidBody3D
var _body: Node3D
var _hinge: Node3D
var _book
var _notices # notice_queue.gd, shared with the trials and the hauls
var _touch := false
var _plate: Node3D # in `_body`
var _stops: Array[Dictionary] = [] # of the route, in order
var _line := PackedVector2Array() # of the route, on the map
var _map := {} # the last state for the maps; empty: build it again
var _map_place := Vector2i.ZERO # what it was built for: the start and run.next, or no lap
var _metres: Array[float] = [] # the lengths of all routes
var _waits: Array[Vector3] = [] # their signs, where the first shark waits
var _signs := Node3D.new()
var _frames := 0
var _available := false
var _towing := false
var _laps := 0 # since `seed` was set
var _start := 0 # the stop where the lap began
var _served := -1 # the stop that was served and not left yet
var _closest := 0.0 # m to the start since a teleport took hold of it again, else 0
var _queue := UNKNOWN # the stop whose queue is shown, -1 for none
var _landed := false # a teleport since the last step
var _idle := 0.0 # s since the last stop
var _door := -1.0 # s since it began to open, negative while it is shut
var _shut_from := 0.0 # s of `_door`
var _at := 0 # the stop of the exchange
var _words := "" # about it, for when the door is shut
var _call := "" # the message of the start
var _history: Array[float] = [] # comfort of the last JOLT_TIME

func setup(course: Node3D, car: RigidBody3D, body: Node3D, hinge: Node3D, book, notices, touch: bool) -> void:
    _course = course
    _car = car
    _body = body
    _hinge = hinge
    _book = book
    _notices = notices
    _touch = touch
    for one: Dictionary in Routes.ROUTES:
        _metres.append(Routes.length(one.number,course))
    _load_route()
    _plate = Plate.make(route)
    body.add_child(_plate)
    _signs.name = "BusStops"
    add_child(_signs)
    sharks = Sharks.new()
    sharks.name = "BusSharks"
    add_child(sharks)
    sharks.setup(body)
    seed = randi()

func set_route(number: int) -> void:
    if active() or number==route:
        return
    route = number
    Plate.set_number(_plate,route)
    _load_route()
    if _frames>=BUILD_FRAME:
        _find_waits()
    _hold(-1)
    _fresh_queues()

func step(dt: float, available: bool, towing: bool) -> void:
    _step_lap(dt,available,towing)
    Plate.set_lit(_plate,active())

func _step_lap(dt: float, available: bool, towing: bool) -> void:
    _available = available
    _towing = towing
    if _frames<BUILD_FRAME:
        _frames += 1
        if _frames<BUILD_FRAME:
            return
        _build_stops()
    if _landed and run.active and run.next==1:
        _hold(_start,_distance(_start))
    _landed = false
    if _served>=0:
        _closest = minf(_closest,_distance(_served))
        if _distance(_served)>_closest+REARM:
            _served = -1
    if active() and (not available or towing):
        _drop()
    _show_queue()
    if locked():
        _step_door(dt)
    elif available and not towing:
        var near := _nearest()
        if near!=_served and _stands(near) and _right_side(near):
            _serve(near)
    if run.active and not locked():
        _idle += dt
        if _idle>=TIMEOUT:
            _drop()
            _notices.push("Маршрут снят: долго без остановок")
    if run.active:
        _step_comfort(dt)
    sharks.step(dt,_car)

func active() -> bool:
    return run.active or locked()

func locked() -> bool:
    return _door>=0.0

func leave() -> void:
    if not active():
        return
    _drop()
    _notices.push("Маршрут снят  ·  акулы пересели на другой автобус")

func rescued() -> void:
    if not active():
        return
    _notices.hold(_notices.MESSAGE_TIME) # the game says something about the recovery itself
    _finish_exchange()
    if run.active:
        care.penalize(Care.RESCUE)
        _notices.push("Акул тряхнуло: комфорт −%d %%" % roundi(Care.RESCUE))

func teleported() -> void:
    _finish_exchange()
    sharks.finish()
    care.skip(Care.SETTLE)
    _history.clear()
    _landed = true

func hud() -> String:
    if locked():
        return "МАРШРУТ %d  ·  %s  ·  %s" % [route,_stops[_at].name,"посадка" if run.active else "конечная"]
    if not _available or _frames<BUILD_FRAME:
        return ""
    var near := _nearest()
    if elsewhere():
        return "" if _towing else _other_stop()
    if not run.active and near==_served:
        return ""
    if not run.active and _towing:
        return "АВТОБУС  ·  с прицепом на маршрут нельзя" if _stands(near) else ""
    if _stands(near) and near!=_served:
        if run.active and _behind(near):
            return "МАРШРУТ %d  ·  эта остановка уже позади" % route
        if not _right_side(near):
            return "АВТОБУС  ·  Поверни правый борт к остановке"
    if run.active:
        return "МАРШРУТ %d  →  %s  ·  %d м" % [route,_stops[_next()].name,roundi(_distance(_next()))]
    return "АВТОБУС %d  ·  правым бортом к остановке" % route

func elsewhere() -> bool:
    return not active() and _distance(_nearest())>=HINT_REACH

func status() -> String:
    if not active():
        return ""
    var words := "АКУЛЫ %d / %d  ·  КОМФОРТ %d %%" % [sharks.seated().size(),Routes.SEATS.size(),
        floori(maxf(0.0,care.integrity-Run.SKIP_COST*run.skipped))]
    var leaving := 0 if locked() else run.leaving(_next()) # while they get in, the seats do not match it yet
    return words+("  ·  выходят %d" % leaving if leaving>0 else "")

func target() -> Variant:
    return _stops[_next()].park if run.active else null

func map_state() -> Dictionary:
    if not _available:
        return {}
    var place := Vector2i(_start,run.next) if run.active else Vector2i(-1,-1)
    if _map.is_empty() or place!=_map_place:
        _map_place = place
        _map = _map_now()
    return _map

func pages() -> Array:
    var out := []
    for i in Routes.ROUTES.size():
        var one: Dictionary = Routes.ROUTES[i]
        out.append({"number":one.number,"title":one.title,"van":one.van,"metres":_metres[i],
            "stops":one.stops.map(func(id: String) -> String: return Routes.STOPS[id].name),
            "stars":_book.record("bus/%d/stars" % one.number),"comfort":_book.record("bus/%d/comfort" % one.number)})
    return out

func _map_now() -> Dictionary:
    var points := _line
    var done := 0
    if run.active:
        var from := Routes.along(_line,_stops[_start].park)
        var served := Routes.along(_line,_stops[(_start+run.next-1)%_stops.size()].park)
        points = Routes.part(_line,from,served)
        if run.next>1: # else only the start is served, and that part is the whole loop
            done = points.size()
            points.append_array(Routes.part(_line,served,from).slice(1))
    return {"line":points,"stops":PackedVector2Array(_stops.map(func(stop: Dictionary) -> Vector2: return stop.park)),
        "done":done,"next":target(),"color":Fleet.STRIPE[Routes.VAN_ROUTE.find(route)].lightened(0.25)}

## The stops of the route, its line and how strictly it is judged.
func _load_route() -> void:
    var record := Routes.route(route)
    _line = Routes.line(route,_course)
    _map = {}
    _stops.clear()
    for id: String in record.stops:
        _stops.append(Routes.STOPS[id])
    for field: String in COMFORT:
        care.set(field,COMFORT[field])
    care.gain *= record.get("ease",1.0)
    care.gain_flat *= record.get("ease",1.0)

func _find_waits() -> void:
    _waits.clear()
    for stop in _stops:
        _waits.append(_on_ground(Routes.sign_point(stop)))

## The hint at a stop where this van has nothing to do, or "".
func _other_stop() -> String:
    var at := Vector2(_car.global_position.x,_car.global_position.z)
    for id: String in Routes.STOPS:
        if at.distance_to(Routes.STOPS[id].park)<HINT_REACH and not route in Routes.routes_of(id):
            var numbers := Routes.routes_of(id)
            return "ОСТАНОВКА  ·  здесь %s %s, твой — %d" % ["маршрут" if numbers.size()==1 else "маршруты"," и ".join(PackedStringArray(numbers.map(str))),route]
    return ""

## Signs of all routes. They are built after MobileQuality.apply(), so its limits are applied here.
func _build_stops() -> void:
    ground = StopArt.ground_of(_course)
    for id: String in Routes.STOPS:
        var stop := StopArt.make(Routes.STOPS[id],Routes.routes_of(id),ground)
        stop.name = "BusStop_"+id
        _signs.add_child(stop)
    _find_waits()
    if phone:
        MobileQuality.limit_far_props(_signs,[])

func _fresh_queues() -> void:
    run.prepare(_stops.size(),seed+_laps)
    _laps += 1
    _queue = UNKNOWN

func _next() -> int:
    return (_start+run.next)%_stops.size()

func _behind(stop: int) -> bool:
    return posmod(stop-_start-1,_stops.size())+1<run.next

func _distance(stop: int) -> float:
    return Vector2(_car.global_position.x,_car.global_position.z).distance_to(_stops[stop].park)

## `closest` is how near the van has been since then.
func _hold(stop: int, closest := 0.0) -> void:
    _served = stop
    _closest = closest

func _nearest() -> int:
    var near := 0
    for i in _stops.size():
        if _distance(i)<_distance(near):
            near = i
    return near

func _on_ground(at: Vector2) -> Vector3:
    return Vector3(at.x,ground.call(at.x,at.y),at.y)

## Standing at a stop, whichever side is turned to it.
func _stands(stop: int) -> bool:
    if _distance(stop)>NEAR or _car.linear_velocity.length()>STOP_SPEED or _body.global_basis.y.dot(Vector3.UP)<0.82:
        return false
    return absf(_body.to_local(_waits[stop]).y)<=2.3

func _right_side(stop: int) -> bool:
    var side := Routes.side(_stops[stop])
    return _body.to_local(_waits[stop]).x>=1.5 and _body.global_basis.x.dot(Vector3(side.x,0.0,side.y))>=0.55

## Only the nearest stop has sharks in the scene, the other queues are numbers.
func _show_queue() -> void:
    var near := _nearest() if _available else -1
    if near>=0 and (_distance(near)>QUEUE_REACH or (near==_served and not run.active)):
        near = -1
    if near==_queue:
        return
    _queue = near
    if near<0:
        sharks.hide_queue()
        return
    var stop := _stops[near]
    var waiting := []
    var spots := []
    for shark: Dictionary in run.queues[near]:
        spots.append(_on_ground(Routes.queue_point(stop,waiting.size())))
        waiting.append({"to":shark.to,"size":shark.size,"color":_stops[shark.to].color})
    sharks.show_queue(waiting,spots,stop.yaw)

## Starts a lap or goes on with it at the stop where the van stands. A stop that is behind changes nothing.
func _serve(stop: int) -> void:
    var starting := not run.active
    var expected := run.next
    var before := run.seats.duplicate()
    var plan := run.start(stop) if starting else run.arrive(stop)
    if plan.is_empty():
        return
    _hold(stop)
    _at = stop
    _idle = 0.0
    if starting:
        _start = stop
        care.reset()
        _history.clear()
        _call = "Маршрут %d «%s»  ·  вези акул по кругу  ·  %s" % [route,Routes.route(route).title,"сойти: ☰ → СОЙТИ" if _touch else "T — сойти"]
        _notices.push(_call)
    elif plan.skipped>0:
        _notices.push(_skipped_words(plan.skipped,_stops[(_start+expected)%_stops.size()].name))
    if not plan.out.is_empty():
        _book.add("bus_sharks",plan.out.size())
        _book.flush()
    # The start and the end have messages of their own.
    _words = "" if starting or plan.final else _served_words(plan)
    var moved := 0
    for seat: int in plan.out:
        sharks.alight(seat,_on_ground(Sharks.exit_point(_stops[stop],moved)),OPEN_TIME+Sharks.STEP*moved)
        moved += 1
    var place := 0
    for seat in run.seats.size():
        if run.seats[seat]!=null and (before[seat]==null or seat in plan.out):
            sharks.board(place,seat,OPEN_TIME+Sharks.STEP*moved)
            place += 1
            moved += 1
    if moved==0:
        _exchange_over()
        return
    _door = 0.0
    _shut_from = OPEN_TIME+Sharks.STEP*(moved-1)+Sharks.TRIP

func _step_door(dt: float) -> void:
    _door += dt
    _hinge.rotation.y = OPEN_ANGLE*smoothstep(0.0,OPEN_TIME,_door)*(1.0-smoothstep(_shut_from,_shut_from+OPEN_TIME,_door))
    if _door>=_shut_from+OPEN_TIME:
        _exchange_over()

## At once: those on the way out are gone, those on the way in sit.
func _finish_exchange() -> void:
    if locked():
        sharks.finish()
        _exchange_over()

func _exchange_over() -> void:
    if locked():
        _door = -1.0
        _hinge.rotation.y = 0.0
    if not _words.is_empty():
        _notices.push(_words)
        _words = ""
    if not run.active:
        _complete()

func _complete() -> void:
    var result := run.result(care.integrity)
    if not result.counted:
        _notices.push("Круг без пассажиров не в зачёт")
    else:
        _book.add("bus_laps",1)
        var better: bool = _book.submit("bus/%d/comfort" % route,result.comfort)
        var stars: bool = _book.submit("bus/%d/stars" % route,result.stars)
        _book.flush()
        improved = improved or better or stars
        _notices.push(_result_words(result,better))
    _fresh_queues()

## Ends the lap without a result. After the last stop there is nothing to take away: the result stays.
func _drop() -> void:
    _words = ""
    _finish_exchange()
    if not run.active:
        return
    sharks.clear_riders()
    _notices.withdraw(_call)
    # The van may stand at a stop: a new lap starts there only after it has left.
    var near := _nearest()
    _hold(near if _distance(near)<=REARM else -1)
    _fresh_queues()

func _step_comfort(dt: float) -> void:
    if locked():
        care.skip(CALM_AFTER_DOOR)
    elif sharks.seated().is_empty():
        care.skip()
    care.step(dt,_car.linear_velocity,_car.global_basis.y)
    _history.append(care.integrity)
    if _history.size()>roundi(JOLT_TIME/dt)+1:
        _history.remove_at(0)
        if _history[0]-care.integrity>=JOLT:
            sharks.bump()
            _history.clear() # and no other one before JOLT_TIME is over

func _served_words(plan: Dictionary) -> String:
    var words: String = _stops[_at].name
    if plan.out.is_empty() and plan["in"].is_empty() and plan.left>0:
        words += "  ·  мест нет"
    else:
        words += "  ·  вышло: %d  ·  вошло: %d" % [plan.out.size(),plan["in"].size()]
    return words+("  ·  не влезло: %d" % plan.left if plan.left>0 else "")

func _skipped_words(count: int, first: String) -> String:
    var price := roundi(Run.SKIP_COST*count)
    if count==1:
        return "Пропущена остановка «%s»  ·  комфорт −%d %%" % [first,price]
    return "Пропущено остановок: %d  ·  комфорт −%d %%" % [count,price]

func _result_words(result: Dictionary, better: bool) -> String:
    return "Круг завершён: маршрут %d  ·  комфорт %d %%  ·  перевезено: %d  ·  звёзд: %d из 3%s" % [
        route,result.comfort,result.carried,result.stars,"  ·  лучший результат" if better else ""]
