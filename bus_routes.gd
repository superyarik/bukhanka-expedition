extends RefCounted
## The bus: its stops, the four loops and the flat geometry of a stop. Data only, no scene.
## STOPS: id -> name, `park` (where the centre of the van stands), `yaw`, `color` (an index in PALETTE).
## `yaw` is that of a scene node, as in SharkTaxi.STOPS: the nose looks to (-sin yaw, -cos yaw), the right side
## to (cos yaw, -sin yaw). The sign stands CURB to the right of `park`.
## ROUTES: number, title, van and the ids of the stops in driving order; after the last one comes the first.
## A route may have `ease`: a factor on both gains of the comfort profile, for a road that is broken itself.
## VAN_ROUTE: GarageFleet.active_id -> the number of the route.
## A stop and the next three on a route differ in colour, so a ribbon names one stop: rides are up to 3 stops.
## route(number) -> the record or {}; routes_of(stop_id) -> the numbers of its routes;
## side(stop), sign_point(stop), queue_point(stop, index) -> x and z in the world.
##
## The comfort of the passengers (COMFORT in shark_bus.gd) was calibrated on whole laps of route 1, 2026-12-23: real
## pedals, every stop served, one line along the road for all manners. The accelerations of five drives of each manner
## (small changes of speed, bends and look-ahead) were recorded, and profiles that differ in all four numbers were
## replayed over them. The goals: three stars for the calm manner, two for the ordinary one, one for the rough one.
## The loss of a lap in %, least…greatest of the five drives:
##   a0 / gain / a0_flat / gain_flat   calm        ordinary    rough
##   6.0 / 3 / 4.0 / 4, chosen          3.1…4.9    23.0…28.3   32.5…40.7
##   6.0 / 3 / 3.5 / 2                  2.9…4.9    21.7…26.7   32.9…40.3   but braking at 4 m/s² has to be free
##   7.0 / 2 / 4.0 / 5                  3.8…4.5    23.3…27.7   31.8…38.6
##   5.5 / 6 / 5.5 / 12                 1.3…6.3    28.8…41.7   42.5…54.6
##   5.5 / 6 / 4.5 / 9                  4.3…9.2    39.6…49.9   54.3…69.0
##   5.0 / 6 / 4.5 / 4                  2.2…8.4    32.8…44.0   46.0…59.8
##   3.0 / 6 / 4.5 / 4, the design     10.9…33.6   86.5…95.2   all of it
## Calm: up to 30 km/h, half the throttle to pull away, 16 km/h over the trough. Ordinary: up to 45 km/h, firm braking.
## Rough: full throttle, the brake to the floor. 30 s of standing and the lock at a stop take nothing.
## Where it is lost: the trough of the road at (-48, -243), the crest at (-98, 10), the ring road round (-265, -155), and
## pulling away on asphalt, where the clutch bites with 6 m/s² under any pedal that moves the van. A driver who floors it
## from every stop but is calm otherwise loses 5.4…7.4; one who does not slow down for the trough loses 7.0…9.5.
##
## The other routes, whole laps, 2026-12-23. The loss in % with the common profile and, on route 2, with its `ease`:
##   the driver                                         2, common   2, ease 0.4   3          4
##   slows down for every ridge and pit, five drives    1.0…2.7     0.4…1.1       0.1…0.2    0.0…0.1
##   15 km/h on the saw-toothed part, else 30           39.7        16.6
##   20 km/h whatever the road                          33.8        13.5
##   25 km/h                                            57.2        22.9
##   30 km/h                                            84.6        33.8          15.0       4.7
## Route 2 has an `ease` because its ring road is saw-toothed by a defect of the terrain: with the common profile a
## steady 20 km/h ends with one star. With 0.4 it is two stars, 30 km/h is one, a driver who watches the road has three.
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
## How high a bump throws the shark, in metres. In front the ceiling is 2.7 cm above the head.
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
const ROUTES: Array = [
    {"number":1,"title":"Западное кольцо","van":"Олива","stops":LOOP_1},
    {"number":2,"title":"Кольцевая","van":"Серая","stops":LOOP_2,"ease":0.4},
    {"number":3,"title":"Горное кольцо","van":"Экспедиция","stops":LOOP_3},
    {"number":4,"title":"Через брод","van":"Mint","stops":LOOP_4}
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
