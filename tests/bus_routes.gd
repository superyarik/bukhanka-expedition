extends SceneTree
## Bus routes without the game: the stops, the order of the loops, the colours and the flat geometry of a stop.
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
