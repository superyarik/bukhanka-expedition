extends "res://tests/bus_exits.gd"
## The route of the bus on both maps: the line and the stops of the van's own route, gone whenever the bus is not
## available (a trailer changes nothing), another one after a swap in a garage, the travelled part and the next stop during a lap. And the caption
## under the map.
const FreeMap = preload("res://free_map.gd")
var maps: Array = []

func _probe() -> void:
    if not start_game():
        return
    await seconds(0.5)
    car.freeze = true
    maps = [game.free_map,game.expanded_map]
    _colours_apart()
    if not bus.has_method("map_state"):
        check(false,"the bus has a state for the maps")
        quit(1)
        return
    _own_route("at the start")
    await _cached()
    await _nothing()
    await _caption()
    await _lap_line()
    await _last_leg()
    await _swap()
    await _drawn_alone()
    print("BUS MAP failures=",failures)
    quit(int(failures!=0))

func colour() -> Color:
    return Routes.route(Routes.VAN_ROUTE[game.garage.active_id]).map_color

func apart(a: Color, b: Color) -> float:
    return Vector3(a.r,a.g,a.b).distance_to(Vector3(b.r,b.g,b.b))

## A line in a colour near that of the roads is taken for a road: the lightened stripe of the olive van was 0.21 away.
func _colours_apart() -> void:
    for one: Dictionary in Routes.ROUTES:
        var own: Color = one.get("map_color",FreeMap.ROAD)
        check(own.a==1.0 and apart(own,FreeMap.ROAD)>=0.35,"route %d: its colour is far from the roads (%.2f)" % [one.number,apart(own,FreeMap.ROAD)])
        var lit := own.lightened(FreeMap.BUS_LIT)
        check(apart(lit,FreeMap.ROAD)>=0.35 and lit.get_luminance()>own.get_luminance()+0.05,"route %d: so is the brighter one of a lap (%.2f)" % [one.number,apart(lit,FreeMap.ROAD)])
        check(apart(own,FreeMap.PAPER)>=0.6,"route %d: and it is far from the paper (%.2f)" % [one.number,apart(own,FreeMap.PAPER)])
        for other: Dictionary in Routes.ROUTES:
            if other.number>one.number:
                check(apart(own,other.get("map_color",FreeMap.ROAD))>=0.2,"the routes %d and %d differ (%.2f)" % [one.number,other.number,apart(own,other.get("map_color",FreeMap.ROAD))])
    check(FreeMap.BUS_WIDTH>=FreeMap.ROAD_WIDTH,"on the large map the line is not thinner than a road")

func parks(number: int) -> PackedVector2Array:
    return PackedVector2Array(Array(Routes.route(number).stops).map(func(id: String) -> Vector2: return Routes.STOPS[id].park))

func projected(map: Control, line: PackedVector2Array) -> PackedVector2Array:
    return PackedVector2Array(Array(line).map(func(p: Vector2) -> Vector2: return map._at(p)))

func length_of(line: PackedVector2Array) -> float:
    var total := 0.0
    for i in line.size()-1:
        total += line[i].distance_to(line[i+1])
    return total

func _own_route(label: String) -> void:
    var number: int = Routes.VAN_ROUTE[game.garage.active_id]
    var line: PackedVector2Array = Routes.line(number,game.course)
    var state: Dictionary = bus.map_state()
    var keys := state.keys()
    keys.sort()
    check(keys==["color","done","line","next","stops"],"%s: the state has its five fields (%s)" % [label,keys])
    check(state.line==line and state.stops==parks(number) and state.color==colour() and state.done==0 and state.next==null,"%s: the line and the stops of the route %d in its colour" % [label,number])
    for map: Control in maps:
        check(map.bus_ahead==projected(map,line) and map.bus_done.is_empty() and map.bus_stops==projected(map,parks(number)) and map.bus_ahead_color==colour() and map.bus_target==null,"%s: the %s map has all of it, nothing travelled, no diamond" % [label,"large" if map.large else "small"])
        var room := Rect2(Vector2.ZERO,map.size)
        check(Array(map.bus_ahead).all(func(p: Vector2) -> bool: return room.has_point(p)),"%s: the line lies inside the %s map" % [label,"large" if map.large else "small"])

func empty() -> bool:
    return bus.map_state().is_empty() and maps.all(func(map: Control) -> bool: return map.bus_ahead.is_empty() and map.bus_done.is_empty() and map.bus_stops.is_empty() and map.bus_target==null)

## Built when the route or the next stop changes, not every frame.
func _cached() -> void:
    var state: Dictionary = bus.map_state()
    await ticks(30)
    check(is_same(state,bus.map_state()) and maps.all(func(map: Control) -> bool: return is_same(map.bus_state,state)),"30 frames later it is the same object, on the maps too")

func _nothing() -> void:
    place("lug")
    await press("toggle_taxi")
    await ticks(3)
    check(game.taxi.enabled and empty(),"no line while the taxi is on")
    await press("toggle_taxi")
    await ticks(3)
    _own_route("after the taxi")
    couple()
    await ticks(3)
    check(game.trailer_rig.attached!=null,"a trailer is coupled")
    _own_route("with a trailer")
    game._show_map(true)
    await ticks(3)
    _fits(("КАРТА ещё раз — журнал" if game.touch_ui else "K — журнал")+"   ·   Линия — маршрут 1   ·   Янтарный — цель","a trailer")
    game._show_map(false)
    await _restore()
    await ticks(3)
    _own_route("after the trailer")
    place("lug")
    game._set_eight_variant(0)
    await ticks(3)
    check(car.eight_by_eight_variant==0 and empty(),"no line for the 8x8")
    game._set_eight_variant(-1)
    await ticks(3)
    _own_route("back in the van")
    game._new_run()
    await ticks(3)
    check(not game.free_mode and empty(),"no line in a timed run")
    game._open_world()
    await ticks(3)
    _own_route("in free roam again")

func _caption() -> void:
    var key := "КАРТА ещё раз — журнал" if game.touch_ui else "K — журнал"
    place("lug")
    game._show_map(true)
    await ticks(3)
    _fits(key+"   ·   Линия — маршрут 1   ·   Янтарный — цель","the bus is available")
    await press("toggle_taxi")
    await ticks(3)
    _fits(key+"   ·   Голубой — такси   ·   Янтарный — цель","the taxi, turned on under the open map")
    await press("toggle_taxi")
    game._set_eight_variant(0)
    await ticks(3)
    _fits(key+"   ·   Янтарный — цель","the 8x8")
    game._set_eight_variant(-1)
    game._show_map(false)
    await ticks(3)

func _fits(words: String, label: String) -> void:
    var wide := width(game.map_legend,words,game.map_legend.get_theme_font_size("font_size"))
    check(game.map_legend.text==words,"the caption with %s (%s)" % [label,game.map_legend.text])
    check(game.map_legend.position.x+wide<=game.expanded_map.position.x+game.expanded_map.size.x,"it is no wider than the map (%.0f px)" % wide)

## From the start of the lap to the last served stop the line is travelled; the leg to the next one is ahead.
func _between(from: String, served: String, to: String, label: String) -> void:
    var number: int = bus.route
    var line: PackedVector2Array = Routes.line(number,game.course)
    var state: Dictionary = bus.map_state()
    var a: float = Routes.along(line,Routes.STOPS[from].park)
    var b: float = Routes.along(line,Routes.STOPS[served].park)
    var length: float = Routes.length(number,game.course)
    var behind: PackedVector2Array = state.line.slice(0,state.done)
    var expected := fposmod(b-a,length)
    check((state.done==0)==(from==served) and absf(length_of(behind)-expected)<0.1 and absf(length_of(state.line)-length)<0.1,"%s: %.0f m of %.0f are behind" % [label,length_of(behind),length])
    var rest: PackedVector2Array = state.line.slice(maxi(state.done-1,0))
    check(state.line[0].distance_to(Routes.STOPS[from].park)<=3.0 and state.line[-1].distance_to(state.line[0])<0.01 and rest[0].distance_to(Routes.STOPS[served].park)<=3.0,"%s: travelled from %s to %s" % [label,from,served])
    var near := INF
    for i in rest.size()-1:
        near = minf(near,Geometry2D.get_closest_point_to_segment(Routes.STOPS[to].park,rest[i],rest[i+1]).distance_to(Routes.STOPS[to].park))
    check(near<=3.0,"%s: the way to %s is ahead" % [label,to])
    check(state.next==Routes.STOPS[to].park and state.stops==parks(number) and state.color==colour(),"%s: the next stop is %s" % [label,to])
    for map: Control in maps:
        check(map.bus_ahead_color==colour().lightened(FreeMap.BUS_LIT) and map.bus_done_color==Color(colour(),0.35),"%s: brighter ahead, dim behind" % label)
        check(map.bus_done==projected(map,behind) and map.bus_ahead==projected(map,rest) and map.bus_target==state.next,"%s: the %s map has both parts and the diamond" % [label,"large" if map.large else "small"])

func _lap_line() -> void:
    await lap("proseka")
    _between("proseka","proseka","khutor","after the start")
    await _cached()
    await serve("khutor")
    _between("proseka","khutor","square","one stop later")
    await serve("pond") # skips two
    _between("proseka","pond","kordon","after skipped stops")
    bus.leave()
    await ticks(3)
    _own_route("after the lap")

func _last_leg() -> void:
    await lap("kordon")
    await serve("pond")
    _between("kordon","pond","kordon","on the last leg")
    await serve("kordon")
    check(not bus.active(),"the lap is over")
    _own_route("after a whole lap")

func _swap() -> void:
    for trim: int in [1,2,3]:
        await take(trim)
        await ticks(3)
        check(bus.map_state().line==Routes.line(trim+1,game.course),"the line follows the van %d" % trim)
        _own_route("after the swap to %s" % game.garage.TRIM_NAMES[trim])
    await lap("northbank")
    _between("northbank","northbank","fork","on the route 4")
    bus.leave()
    await ticks(3)

## An empty state leaves nothing on a map that had a line.
func _drawn_alone() -> void:
    var map: Control = FreeMap.new()
    map.size = Vector2(509,312)
    map.setup(game.world_bounds,[],[],PackedVector3Array(),true)
    root.add_child(map)
    map.set_bus(bus.map_state())
    check(not map.bus_ahead.is_empty() and not map.bus_stops.is_empty(),"set_bus gives a map the line")
    map.set_bus({})
    check(map.bus_ahead.is_empty() and map.bus_done.is_empty() and map.bus_stops.is_empty() and map.bus_target==null,"set_bus({}) takes everything away")
    map.free()
