extends RefCounted
## «Затерянный храм» and the megalodon dig, south of the ring road. Data and flat geometry only.
## The temple axis runs along z; north (+z) looks at the ring road. Local coordinates of the temple
## are world coordinates minus CENTER, without a turn.
const CENTER := Vector2(95.0,-415.0)      # the middle of the pyramid
const LEVEL := 12.4                       # the flattened ground
const FLOOR_TOP := LEVEL+0.06             # the stone floor of the passage
const HALF := 24.0                        # half of the pyramid base
const TIERS := 8                          # 16 m high; the top is a pad of 15.8 m to land on
const TIER_HEIGHT := 2.0
const TIER_INSET := 2.3
const TUNNEL_HALF := 3.75                 # the passage is 7.5 m wide and 6 m high: room for an 8×8 and the camera
const TUNNEL_HEIGHT := 6.0
const CHAMBER_HALF := 8.0                 # the tomb in the middle is 16×16 m and 8 m high
const CHAMBER_HEIGHT := 8.0
const STAIR_HALF := 3.0                   # half of the free width of the east and west stairways
const STAIR_SLOPE := 30.0                 # degrees: the brakes still hold a van here. The crest and the foot are rounded in two bends
const STAIR_BEND := 1.2                   # run of each bend, metres
const STAIR_REACH := 41.5                 # the stairways and their statues end here, from the middle
const DOOR_Z := 9.0                       # local z of the stone door, between the north corridor and the tomb
const DOOR_THICK := 0.9
const DOOR_TIME := 2.5                    # seconds; audio/stone_door.wav grinds for the same time
const PLATE_SIZE := Vector2(6.5,3.5)      # across and along the passage
const PLATE_NORTH_Z := 21.0               # just inside the north portal
const PLATE_TOMB_Z := 0.0                 # in the middle of the tomb, for a drive from the south
## While the van is here the door stays open (local x and z).
const HOLD := Rect2(-9.0,-9.0,18.0,35.0)
const DIG := Vector2(158.0,-416.0)        # the middle of the dig; the skeleton lies along z, its jaws look south
const DIG_HALF := Vector2(13.0,27.0)
const SKELETON_SOUTH := -20.0             # local z of the jaws, from DIG
const SKELETON_NORTH := 12.0              # where the spine leaves the lane
const LANE_HALF := 2.9                    # free width between the ribs is 5.8 m
const SPINE_Y := 5.7                      # underside of the spine above the ground
const BRANCH := [Vector2(95,-286),Vector2(95,-320),Vector2(95,-355),Vector2(95,-389)]
const LOOP := [Vector2(95,-441),Vector2(95,-455),Vector2(108,-465),Vector2(138,-466),Vector2(154,-458),Vector2(158,-444),
    Vector2(158,-392),Vector2(157,-379),Vector2(144,-369),Vector2(110,-366),Vector2(95,-371)]
const ROAD_BOUNDS := Rect2(70.0,-490.0,105.0,225.0)
const SITE := Rect2(45.0,-470.0,150.0,108.0)   # flat ground
const BLEND := 26.0
const TEMPLE_POI := {"id":"temple","name":"Затерянный храм","map_name":"Затерянный храм","x":95.0,"z":-381.0,"radius":30.0,"color":Color("#e2c46a"),"hint":"Наедь на каменную плиту в проезде — дверь откроется"}
const DIG_POI := {"id":"megalodon","name":"Раскоп мегалодона","map_name":"Раскоп","x":171.0,"z":-416.0,"radius":27.0,"color":Color("#e9e2c8"),"hint":"Проедь сквозь челюсти и под хребтом"}

static func origin() -> Vector3:
    return Vector3(CENTER.x,FLOOR_TOP,CENTER.y)

static func dig_origin() -> Vector3:
    return Vector3(DIG.x,LEVEL,DIG.y)

static func tier_half(i: int) -> float:
    return HALF-TIER_INSET*i

static func top_y() -> float:
    return TIERS*TIER_HEIGHT

## The line of a stairway from the top down: x is the distance from the middle of the pyramid, y the height
## above the stone floor. Gentle at the crest and at the foot, so that a van does not catch its belly or its nose.
static func stair_line() -> PackedVector2Array:
    var line := PackedVector2Array([Vector2(tier_half(TIERS-1),top_y())])
    var bends := [STAIR_SLOPE/3.0,STAIR_SLOPE*2.0/3.0]
    var drop := 0.0
    for angle: float in bends:
        drop += STAIR_BEND*tan(deg_to_rad(angle))
    for angle: float in bends:
        line.append(line[-1]+Vector2(STAIR_BEND,-STAIR_BEND*tan(deg_to_rad(angle))))
    var fall := top_y()-2.0*drop
    line.append(line[-1]+Vector2(fall/tan(deg_to_rad(STAIR_SLOPE)),-fall))
    bends.reverse()
    for angle: float in bends:
        line.append(line[-1]+Vector2(STAIR_BEND,-STAIR_BEND*tan(deg_to_rad(angle))))
    # The last tread sinks into the ground.
    line.append(line[-1]+Vector2(0.14/tan(deg_to_rad(bends[-1])),-0.14))
    return line

## Height of a stairway at the distance `s` from the middle.
static func stair_height(s: float) -> float:
    var line := stair_line()
    if s <= line[0].x:
        return line[0].y
    for i in range(1,line.size()):
        if s <= line[i].x:
            return lerpf(line[i-1].y,line[i].y,(s-line[i-1].x)/(line[i].x-line[i-1].x))
    return line[-1].y

## Where a stairway meets the ground, from the middle of the pyramid.
static func stair_foot() -> float:
    return stair_line()[-2].x

## Under the stone: the camera is kept low here and the snow does not fall.
static func indoors(p: Vector2) -> bool:
    var q := (p-CENTER).abs()
    return q.y < HALF+0.5 and (q.x < TUNNEL_HALF+0.4 or (q.x < CHAMBER_HALF+0.4 and q.y < CHAMBER_HALF+0.4))

## The stone floor and the pyramid: no grass tracks here.
static func footprint(p: Vector2) -> bool:
    var q := (p-CENTER).abs()
    return (q.x < HALF+0.6 and q.y < HALF+0.6) or (q.x < 6.5 and q.y < HALF+7.0) or (q.y < STAIR_HALF+1.6 and q.x < STAIR_REACH)

## No trees and no stones on the site.
static func keep_clear(p: Vector2) -> bool:
    return SITE.grow(8.0).has_point(p) or branch_distance(p) < 9.5

static func branch_distance(p: Vector2) -> float:
    var dist := 24.0
    if not ROAD_BOUNDS.has_point(p):
        return dist
    for road: Array in [BRANCH,LOOP]:
        for i in range(road.size()-1):
            var a: Vector2 = road[i]
            var b: Vector2 = road[i+1]
            var d := b-a
            var t := clampf((p-a).dot(d)/d.length_squared(),0.0,1.0)
            dist = minf(dist,p.distance_to(a+d*t))
    return dist

static func shape_height(p: Vector2, height: float) -> float:
    if not SITE.grow(BLEND).has_point(p):
        return height
    var q := (p-SITE.get_center()).abs()-SITE.size*0.5
    var w := 1.0-smoothstep(0.0,BLEND,maxf(q.x,q.y))
    return lerpf(height,LEVEL,w)

static func tint(p: Vector2, c: Color) -> Color:
    if not SITE.grow(BLEND).has_point(p):
        return c
    # Trodden sand before the portals and bare soil over the dig.
    var q := (p-CENTER).abs()
    var court := (1.0-smoothstep(HALF+4.0,HALF+16.0,maxf(q.x,q.y)))*0.55
    var d := (p-DIG).abs()
    var soil := (1.0-smoothstep(0.0,7.0,maxf(d.x-DIG_HALF.x,d.y-DIG_HALF.y)))*0.86
    var fleck := 0.5+0.2*sin(p.x*0.83+p.y*0.37)+0.14*sin(p.x*0.29-p.y*1.07)
    c = c.lerp(Color("#a99f80").lerp(Color("#c2b792"),fleck),court)
    return c.lerp(Color("#7c6449").lerp(Color("#9b805c"),fleck),soil)
