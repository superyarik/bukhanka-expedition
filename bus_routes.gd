extends RefCounted
## The bus: its stops, the four loops and the flat geometry of a stop. Data only, no scene.
## STOPS: id -> name, `park` (where the centre of the van stands), `yaw`, `color` (an index in PALETTE).
## `yaw` is that of a scene node, as in SharkTaxi.STOPS: the nose looks to (-sin yaw, -cos yaw), the right side
## to (cos yaw, -sin yaw). The sign stands CURB to the right of `park`.
## ROUTES: number, title, van and the ids of the stops in driving order; after the last one comes the first.
## `map_color` is that of its line on the map: chosen against the roads there, not the paint of the van.
## A route may have `ease`: a factor on both gains of the comfort profile, for a road that is broken itself.
## VAN_ROUTE: GarageFleet.active_id -> the number of the route.
## A stop and the next three on a route differ in colour, so a ribbon names one stop: rides are up to 3 stops.
## route(number) -> the record or {}; routes_of(stop_id) -> the numbers of its routes;
## side(stop), sign_point(stop), queue_point(stop, index) -> x and z in the world.
## line(number, course) -> the road of a route for the map, from its `legs`; length(number, course) -> m;
## along(line, at), part(line, from, to) -> places on it and what lies between them.
##
## The comfort of the passengers (COMFORT in shark_bus.gd) was calibrated on whole laps of route 1, 2026-12-23: real
## pedals, every stop served, one line along the road for all manners. The accelerations of five drives of each manner
## (small changes of speed, bends and look-ahead) were recorded, and profiles that differ in all four numbers were
## replayed over them. The goals: three stars for the calm manner, two for the ordinary one, one for the rough one.
## The loss of a lap in %, least…greatest of the five drives; the ordinary lap of tests/bus_bench.gd took 22.0, a little
## less than any of the five:
##   a0 / gain / a0_flat / gain_flat   calm        ordinary    rough
##   6.0 / 3 / 4.0 / 4, chosen          3.1…4.9    23.0…28.3   32.5…40.7
##   6.0 / 3 / 3.5 / 2                  2.9…4.9    21.7…26.7   32.9…40.3   but braking at 4 m/s² has to be free
##   7.0 / 2 / 4.0 / 5                  3.8…4.5    23.3…27.7   31.8…38.6
##   5.5 / 6 / 5.5 / 12                 1.3…6.3    28.8…41.7   42.5…54.6
##   5.5 / 6 / 4.5 / 9                  4.3…9.2    39.6…49.9   54.3…69.0
##   5.0 / 6 / 4.5 / 4                  2.2…8.4    32.8…44.0   46.0…59.8
## The design began with 3.0 / 6 / 4.5 / 4. On an earlier line, which left the road at the trough, that took 6.4…18.0 from
## the calm manner, 67…77 from the ordinary and 69…81 from the rough one.
## Calm: up to 30 km/h, half the throttle to pull away, 16 km/h over the trough. Ordinary: up to 45 km/h, firm braking.
## Rough: full throttle, the brake to the floor. 30 s of standing and the lock at a stop take nothing.
## Where it is lost: the trough of the road at (-48, -243), the crest at (-98, 10), the ring road round (-265, -155), and
## pulling away on asphalt, where the clutch bites with 6 m/s² under any pedal that moves the van. A driver who floors it
## from every stop but is calm otherwise loses 5.4…7.4; one who does not slow down for the trough loses 7.0…9.5.
##
## The other routes, whole laps, 2026-12-23. The loss in % with the common profile and, on route 2, with its `ease`.
## All were driven but for the 0.4…1.1, which is 0.4 of the 1.0…2.7:
##   the driver                                         2, common   2, ease 0.4   3          4
##   slows down for every ridge and pit, five drives    1.0…2.7     0.4…1.1       0.1…0.2    0.0…0.1
##   15 km/h on the saw-toothed part, else 30           39.7        16.6
##   20 km/h whatever the road                          33.8        13.5
##   25 km/h                                            57.2        22.9
##   30 km/h                                            84.6        28.2…38.3     15.0       4.7
## Route 2 has an `ease` because its ring road is saw-toothed by a defect of the terrain: with the common profile a
## steady 20 km/h ends with one star. With 0.4 it is two stars, and a driver who watches the road has three. 30 km/h is on
## the line between one star and two: five drives with the speed ±1 m/s and the look ±2 m lost 28.2…38.3, the middle one 33.8.
## The thresholds, the price of a recovery, of a skipped stop and of lying on the side stay as they are. The worst part,
## 46 of the 85, is from (-200, 512) to (-335, 305). The other bad places: (177, -245), (274, -145), (296, -110),
## (309, -86), (320, -60), (331, -33), (359, 120), (-359, 179), (-355, 71).
## Route 3 stays on the common profile: a steady 30 km/h is worth two stars, a driver who slows down has three. Its rough
## part is the branch from (102, 428) to (164, 494).
## The mud pit at 20 km/h, the way round it and the ford in 4L at 10 km/h take nothing.
const CURB := 6.0 # m from `park` to the sign
const QUEUE_STEP := 0.9 # m between the sharks of a queue
## Centres of the sharks in the frame of the body, in the order the seats fill.
const SEATS: Array[Vector3] = [
    Vector3(0.55,1.00,1.19), # the bench, right end: farther out than SharkTaxi.SEAT, off the face of the cabin plush
    Vector3(-0.55,1.00,1.19), # the bench, left end
    Vector3(0.48,1.21,-1.35) # the front passenger seat
]
## Rotations there, in the frame of the body (the nose of the model is -X). On the bench a shark lies and looks
## forward. In front it sits: nose 72° up, the back against the seat, the tail on the cushion.
const SEAT_TURNS: Array[Vector3] = [Vector3(0.0,-PI*0.5,0.0),Vector3(0.0,-PI*0.5,0.0),Vector3(0.0,-PI*0.5,-PI*0.4)]
## The largest scale of a shark on the seat. Between the front seat and the dashboard there is room for 0.55.
const SEAT_SIZES: Array[float] = [1.0,1.0,0.55]
## How high a bump throws the shark, in metres. In front a low hop: it was made under a lower ceiling.
const SEAT_BUMPS: Array[float] = [0.06,0.06,0.012]
const PALETTE: Array[Color] = [
    Color("#f2c94c"),Color("#eb5757"),Color("#6fcf97"),Color("#56ccf2"),
    Color("#bb6bd9"),Color("#f2994a"),Color("#f4f1de"),Color("#2d9cdb")
]
const STOPS: Dictionary = {
    # Route 1.
    "kordon":{"name":"Лесной кордон","park":Vector2(0.0,-11.5),"yaw":-3.142,"color":0},
    "proseka":{"name":"Просека","park":Vector2(-176.9,28.4),"yaw":1.896,"color":1},
    "khutor":{"name":"Западный хутор","park":Vector2(-305.7,61.6),"yaw":1.760,"color":2},
    "square":{"name":"Северный · площадь","park":Vector2(-345.5,-91.0),"yaw":-1.571,"color":3},
    "opushka":{"name":"Опушка","park":Vector2(-204.9,-222.8),"yaw":-0.874,"color":4}, # and route 2
    "pond":{"name":"Южный пруд","park":Vector2(-67.5,-273.4),"yaw":-2.531,"color":5},
    # Route 2.
    "lug":{"name":"Луг","park":Vector2(20.0,-301.3),"yaw":-1.618,"color":0},
    "wash":{"name":"Грязь и мойка","park":Vector2(252.3,-174.4),"yaw":-2.448,"color":1},
    "fordturn":{"name":"Поворот на брод","park":Vector2(337.4,-11.9),"yaw":-2.858,"color":2},
    "drift":{"name":"Дрифт-полигон","park":Vector2(355.0,216.6),"yaw":2.997,"color":3},
    "yard":{"name":"Полигон прицепов","park":Vector2(265.2,443.8),"yaw":2.509,"color":0},
    "birches":{"name":"Берёзки","park":Vector2(-152.5,546.1),"yaw":1.064,"color":5},
    "quarry":{"name":"Белый карьер","park":Vector2(-274.9,430.2),"yaw":0.593,"color":6},
    "gate":{"name":"Северный · въезд","park":Vector2(-330.6,-33.0),"yaw":-0.349,"color":7},
    # Route 3.
    "bor":{"name":"Бор","park":Vector2(77.8,411.3),"yaw":-2.083,"color":0},
    "station":{"name":"Станция Тихая","park":Vector2(224.2,609.2),"yaw":-1.798,"color":1},
    "pass":{"name":"Перевал","park":Vector2(394.1,472.2),"yaw":-0.417,"color":2},
    "hangar":{"name":"Горный ангар","park":Vector2(427.6,327.7),"yaw":0.108,"color":3},
    "yardturn":{"name":"Поворот на полигон","park":Vector2(203.6,279.6),"yaw":1.371,"color":4},
    "mill":{"name":"Мельница","park":Vector2(34.1,266.8),"yaw":1.638,"color":5},
    # Route 4.
    "southbank":{"name":"Южный берег","park":Vector2(440.2,-0.8),"yaw":-2.087,"color":0},
    "northbank":{"name":"Северный берег","park":Vector2(437.1,150.0),"yaw":2.485,"color":1},
    "fork":{"name":"Развилка у брода","park":Vector2(351.6,47.5),"yaw":0.181,"color":2}
}
const LOOP_1: Array[String] = ["kordon","proseka","khutor","square","opushka","pond"]
const LOOP_2: Array[String] = ["lug","wash","fordturn","drift","yard","birches","quarry","gate","opushka"]
const LOOP_3: Array[String] = ["bor","station","pass","hangar","yardturn","mill"]
const LOOP_4: Array[String] = ["southbank","northbank","fork"]
## A leg is a point, {"spur": [road, from, to]} or {"link": …} for the points of a road of the terrain, `from` may be
## greater than `to`; {"ring": [from, to]} in degrees or {"course": [z from, z to]} for the timed course. Where two roads
## meet, the end point of one of them is left out: with both, the line would turn back for a few metres.
const LEGS_1: Array = [{"spur":[0,4,1]},{"link":[3,0,3]},Vector2(-389,-91),Vector2(-323,-91),{"ring":[210.6,257.2]},{"spur":[3,1,4]}]
const LEGS_2: Array = [{"ring":[0.0,360.0]}]
const LEGS_3: Array = [{"course":[269.0,376.0]},{"spur":[1,0,3]},{"link":[7,0,10]},{"spur":[2,1,5]}]
const LEGS_4: Array = [{"link":[4,1,6]},{"ring":[3.4,-16.0]}]
const RING_STEP := 2.0 # degrees
const COURSE_STEP := 4.0 # m
const ROUTES: Array = [
    {"number":1,"title":"Западное кольцо","van":"Олива","stops":LOOP_1,"legs":LEGS_1,"map_color":Color(0.74,0.85,0.30)},
    {"number":2,"title":"Кольцевая","van":"Серая","stops":LOOP_2,"legs":LEGS_2,"map_color":Color(0.66,0.80,0.96),"ease":0.4},
    {"number":3,"title":"Горное кольцо","van":"Экспедиция","stops":LOOP_3,"legs":LEGS_3,"map_color":Color(0.96,0.63,0.48)},
    {"number":4,"title":"Через брод","van":"Mint","stops":LOOP_4,"legs":LEGS_4,"map_color":Color(0.69,0.86,0.76)}
]
const VAN_ROUTE := [1,2,3,4]

static func route(number: int) -> Dictionary:
    for one: Dictionary in ROUTES:
        if one.number==number:
            return one
    return {}

static func routes_of(stop_id: String) -> Array[int]:
    var numbers: Array[int] = []
    for one: Dictionary in ROUTES:
        if stop_id in one.stops:
            numbers.append(one.number)
    return numbers

## From `park` to the sign, length 1: the right side of a van that stands by `yaw`.
static func side(stop: Dictionary) -> Vector2:
    return Vector2(cos(stop.yaw),-sin(stop.yaw))

static func sign_point(stop: Dictionary) -> Vector2:
    return stop.park+side(stop)*CURB

## Place 0 is at the sign, the next ones go back along the road; the bench is on the other side of the sign.
static func queue_point(stop: Dictionary, index: int) -> Vector2:
    return sign_point(stop)+Vector2(sin(stop.yaw),cos(stop.yaw))*QUEUE_STEP*index

## The line of a route on the map, x and z: closed, the last point is the first one. `course` is the terrain or its script.
static func line(number: int, course) -> PackedVector2Array:
    var points := PackedVector2Array()
    for leg: Variant in route(number).legs:
        if leg is Vector2:
            points.append(leg)
        elif leg.has("ring"):
            for angle in _steps(leg.ring,RING_STEP):
                points.append(course.LOOP_CENTER+course.LOOP_RADII*Vector2.from_angle(deg_to_rad(angle)))
        elif leg.has("course"):
            for z in _steps(leg.course,COURSE_STEP):
                points.append(Vector2(course.center_x(z),z))
        else:
            var span: Array = leg.values()[0]
            var road: Array = (course.SPURS if leg.has("spur") else course.Layout.LINKS)[span[0]]
            var way := signi(span[2]-span[1])
            for i in range(span[1],span[2]+way,way):
                points.append(road[i])
    if points[-1].is_equal_approx(points[0]):
        points[-1] = points[0]
    else:
        points.append(points[0])
    return points

## m
static func length(number: int, course) -> float:
    return _length(line(number,course))

## How far along the line its nearest point to `at` is, m.
static func along(points: PackedVector2Array, at: Vector2) -> float:
    var best := INF
    var found := 0.0
    var passed := 0.0
    for i in points.size()-1:
        var spot := Geometry2D.get_closest_point_to_segment(at,points[i],points[i+1])
        if at.distance_to(spot)<best:
            best = at.distance_to(spot)
            found = passed+points[i].distance_to(spot)
        passed += points[i].distance_to(points[i+1])
    return found

## The part of a closed line between two places along it, over its end if `to` is not after `from`.
## No point comes twice in a row.
static func part(points: PackedVector2Array, from: float, to: float) -> PackedVector2Array:
    if to<=from:
        var over := part(points,from,_length(points))
        over.append_array(part(points,0.0,to).slice(1) if to>0.0 else PackedVector2Array())
        return over
    var out := PackedVector2Array()
    var passed := 0.0
    for i in points.size()-1:
        var step := points[i].distance_to(points[i+1])
        if out.is_empty() and passed+step>=from:
            out.append(points[i].move_toward(points[i+1],from-passed))
        if not out.is_empty():
            if passed+step>=to:
                _add(out,points[i].move_toward(points[i+1],to-passed))
                return out
            _add(out,points[i+1])
        passed += step
    return out

static func _add(points: PackedVector2Array, at: Vector2) -> void:
    if not points[-1].is_equal_approx(at):
        points.append(at)

static func _length(points: PackedVector2Array) -> float:
    var total := 0.0
    for i in points.size()-1:
        total += points[i].distance_to(points[i+1])
    return total

## From one end of `span` to the other, both included.
static func _steps(span: Array, step: float) -> PackedFloat32Array:
    var count := ceili(absf(span[1]-span[0])/step)
    var out := PackedFloat32Array()
    for i in count+1:
        out.append(lerpf(span[0],span[1],float(i)/count))
    return out
