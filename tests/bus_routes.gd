extends SceneTree
## Bus routes without the game: the stops, the order of the loops, the colours, the flat geometry of a stop and the
## line of a route on the map.
## The signs from the table of the design: they catch a typo in `park` or `yaw`.
const SIGNS := {
    "kordon":Vector2(-6.0,-11.5),"proseka":Vector2(-178.8,22.7),"khutor":Vector2(-306.8,55.7),
    "square":Vector2(-345.5,-85.0),"opushka":Vector2(-201.0,-218.2),"pond":Vector2(-72.4,-270.0),
    "lug":Vector2(19.7,-295.3),"wash":Vector2(247.6,-170.6),"fordturn":Vector2(331.7,-10.2),
    "drift":Vector2(349.1,215.7),"yard":Vector2(260.4,440.2),"birches":Vector2(-149.5,540.9),
    "quarry":Vector2(-269.9,426.9),"gate":Vector2(-325.0,-30.9),
    "bor":Vector2(74.8,416.5),"station":Vector2(222.8,615.0),"pass":Vector2(399.6,474.6),
    "hangar":Vector2(433.5,327.1),"yardturn":Vector2(204.8,273.8),"mill":Vector2(33.7,260.8),
    "southbank":Vector2(437.3,4.5),"northbank":Vector2(432.4,146.4),"fork":Vector2(357.5,46.4)
}
const COUNTS := {1:6,2:9,3:6,4:3}
const LENGTHS := {1:1260.0,2:2540.0,3:1360.0,4:510.0} # m, from the table of the design
var Routes: GDScript
var failures := 0

func _initialize() -> void:
    if ResourceLoader.exists("res://bus_routes.gd"):
        Routes = load("res://bus_routes.gd")
    if Routes==null:
        check(false,"the bus routes exist")
        quit(1)
        return
    _routes()
    _stops()
    _colours()
    _geometry()
    _lines()
    print("BUS ROUTES failures=",failures)
    quit(int(failures!=0))

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func _routes() -> void:
    var numbers: Array[int] = []
    for route: Dictionary in Routes.ROUTES:
        numbers.append(route.number)
        var known := true
        var once := {}
        for id: String in route.stops:
            known = known and Routes.STOPS.has(id)
            once[id] = true
        check(known,"route %d: every stop is known" % route.number)
        check(route.stops.size()>=3 and route.stops.size()==COUNTS.get(route.number,-1),"route %d has %d stops" % [route.number,route.stops.size()])
        check(once.size()==route.stops.size(),"route %d calls at a stop once" % route.number)
        check(route.title!="" and route.van!="","route %d has a title and a van" % route.number)
        var ease_by: float = route.get("ease",1.0)
        check(ease_by>0.0 and ease_by<=1.0,"route %d: the ease is absent or within (0, 1] (%.2f)" % [route.number,ease_by])
        check(Routes.route(route.number)==route,"route(%d) finds it" % route.number)
    numbers.sort()
    check(numbers==[1,2,3,4],"the numbers are 1…4, each once (%s)" % [numbers])
    check(Routes.route(5).is_empty(),"there is no route 5")
    var vans: Array = Routes.VAN_ROUTE.duplicate()
    vans.sort()
    check(vans==[1,2,3,4],"the four vans cover the routes 1…4")
    var fleet: GDScript = load("res://garage_fleet.gd")
    for i in Routes.VAN_ROUTE.size():
        check(Routes.route(Routes.VAN_ROUTE[i]).van==fleet.TRIM_NAMES[i],"van %d is «%s»" % [i,fleet.TRIM_NAMES[i]])

func _stops() -> void:
    check(Routes.STOPS.size()==23,"there are 23 stops (%d)" % Routes.STOPS.size())
    var names := {}
    for id: String in Routes.STOPS:
        names[Routes.STOPS[id].name] = true
        var expected: Array[int] = []
        for route: Dictionary in Routes.ROUTES:
            if id in route.stops:
                expected.append(route.number)
        check(not expected.is_empty() and Routes.routes_of(id)==expected,"%s is on the routes %s" % [id,expected])
    check(names.size()==Routes.STOPS.size(),"every stop has its own name")
    # One record for both routes, so one `park` and one colour.
    check(Routes.routes_of("opushka")==[1,2],"opushka is shared by the routes 1 and 2")
    check(Routes.routes_of("nowhere").is_empty(),"an unknown stop is on no route")
    check(Routes.SEATS.size()==3,"three seats")
    check(Routes.SEAT_TURNS.size()==Routes.SEATS.size() and Routes.SEAT_SIZES.size()==Routes.SEATS.size() and Routes.SEAT_BUMPS.size()==Routes.SEATS.size(),"each seat has its turn, its size and its bump")

func _colours() -> void:
    check(Routes.PALETTE.size()==8,"eight colours")
    for route: Dictionary in Routes.ROUTES:
        var ids: Array = route.stops
        var clash := ""
        for i in ids.size():
            var seen := {}
            for ahead in mini(4,ids.size()):
                var id: String = ids[(i+ahead)%ids.size()]
                var color: int = Routes.STOPS[id].color
                if seen.has(color) or color<0 or color>=Routes.PALETTE.size():
                    clash += " "+id
                seen[color] = true
        check(clash=="","route %d: a stop and the next three differ in colour%s" % [route.number,clash])

func _geometry() -> void:
    check(SIGNS.size()==Routes.STOPS.size(),"the table of signs is complete")
    for id: String in Routes.STOPS:
        var stop: Dictionary = Routes.STOPS[id]
        var post: Vector2 = Routes.sign_point(stop)
        var nose := Vector2(-sin(stop.yaw),-cos(stop.yaw))
        var offset: Vector2 = post-stop.park
        # In (x, z) the right side is the nose turned by +90°.
        check(absf(offset.length()-Routes.CURB)<0.001 and nose.rotated(PI*0.5).dot(offset)>Routes.CURB-0.001,"%s: the sign is %.1f m to the right" % [id,Routes.CURB])
        check(SIGNS.has(id) and (post-SIGNS[id]).abs()[(post-SIGNS[id]).abs().max_axis_index()]<=0.1,"%s: the sign is where the design puts it (%.2f, %.2f)" % [id,post.x,post.y])
        check(absf(Routes.side(stop).length()-1.0)<0.001,"%s: the side is a unit vector" % id)
        var queue_ok: bool = Routes.queue_point(stop,0).distance_to(post)<0.001
        for i in range(1,4):
            var step: Vector2 = Routes.queue_point(stop,i)-Routes.queue_point(stop,i-1)
            queue_ok = queue_ok and step.distance_to(-nose*Routes.QUEUE_STEP)<0.001
        check(queue_ok,"%s: the queue starts at the sign and goes back along the road" % id)

## The nearest point of a polyline: [the distance to it, how far along the line it is], m.
func nearest(line: PackedVector2Array, at: Vector2) -> Array:
    var best := [INF,0.0]
    var passed := 0.0
    for i in line.size()-1:
        var spot := Geometry2D.get_closest_point_to_segment(at,line[i],line[i+1])
        if at.distance_to(spot)<best[0]:
            best = [at.distance_to(spot),passed+line[i].distance_to(spot)]
        passed += line[i].distance_to(line[i+1])
    return best

func length_of(line: PackedVector2Array) -> float:
    var total := 0.0
    for i in line.size()-1:
        total += line[i].distance_to(line[i+1])
    return total

func _lines() -> void:
    var course: GDScript = load("res://expedition_terrain.gd")
    var roads: Array[PackedVector2Array] = course.map_paths()
    for route: Dictionary in Routes.ROUTES:
        var number: int = route.number
        var line: PackedVector2Array = Routes.line(number,course)
        var length := length_of(line)
        print("LINE %d: %.1f m, %d points" % [number,length,line.size()])
        check(line.size()>10 and line[0].is_equal_approx(line[-1]),"line %d is closed" % number)
        check(absf(length-LENGTHS[number])<=LENGTHS[number]*0.03,"line %d is as long as the design says (%.0f of %.0f m)" % [number,length,LENGTHS[number]])
        check(absf(Routes.length(number,course)-length)<0.01,"length(%d) is that of the line" % number)
        var region: Rect2 = course.WORLD_BOUNDS
        check(Array(line).all(func(p: Vector2) -> bool: return region.has_point(p)),"line %d stays in the world" % number)
        var far := 0.0
        var places: Array[float] = []
        for id: String in route.stops:
            var spot := nearest(line,Routes.STOPS[id].park)
            far = maxf(far,spot[0])
            places.append(spot[1])
            check(absf(Routes.along(line,Routes.STOPS[id].park)-spot[1])<0.01,"line %d: along() finds %s" % [number,id])
        check(far<=3.0,"line %d passes every stop (%.2f m at most)" % [number,far])
        var ordered := true
        for i in range(1,places.size()):
            ordered = ordered and fposmod(places[i]-places[0],length)>fposmod(places[i-1]-places[0],length)
        check(ordered,"line %d passes the stops in the order of the route (%s)" % [number,places])
        # A picture of the road: no jump across the map, no spike, no doubled point.
        var off := 0.0
        var turn := 0.0
        var short := INF
        for i in line.size()-1:
            var a := line[i]
            var b := line[i+1]
            short = minf(short,a.distance_to(b))
            var after := line[i+2] if i+2<line.size() else line[1]
            turn = maxf(turn,absf((b-a).angle_to(after-b)))
            for step in range(ceili(a.distance_to(b))+1):
                var at := a.move_toward(b,step)
                off = maxf(off,roads.map(func(road: PackedVector2Array) -> float: return nearest(road,at)[0]).min())
        check(off<7.0,"line %d stays on the drawn roads (%.1f m off at most)" % [number,off])
        check(turn<deg_to_rad(120.0) and short>1.0,"line %d has no spike and no doubled point (%.0f°, %.1f m)" % [number,rad_to_deg(turn),short])
        # The part between two stops, the second time over the end of the line.
        var there: PackedVector2Array = Routes.part(line,places[0],places[1])
        var back: PackedVector2Array = Routes.part(line,places[1],places[0])
        check(nearest(there,Routes.STOPS[route.stops[0]].park)[1]<0.01 and there[-1].distance_to(back[0])<0.01 and back[-1].distance_to(there[0])<0.01,"line %d: a part begins and ends at the stops" % number)
        check(absf(length_of(there)-fposmod(places[1]-places[0],length))<0.05 and absf(length_of(there)+length_of(back)-length)<0.05,"line %d: the two parts are the whole loop" % number)
        check(absf(length_of(Routes.part(line,places[2],places[2]))-length)<0.05,"line %d: from a stop to itself is the whole loop" % number)
    var square := PackedVector2Array([Vector2(0,0),Vector2(10,0),Vector2(10,10),Vector2(0,10),Vector2(0,0)])
    check(Routes.part(square,10.0,25.0)==PackedVector2Array([Vector2(10,0),Vector2(10,10),Vector2(5,10)]),"a part that begins at a corner has it once")
    check(Routes.part(square,30.0,10.0)==PackedVector2Array([Vector2(0,10),Vector2(0,0),Vector2(10,0)]),"also over the end of the line")
