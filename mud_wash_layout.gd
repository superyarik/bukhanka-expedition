extends RefCounted

const MUD := Vector2(228,-199)
const WASH := Vector2(253,-196)
const SITE := Vector2(240,-198)
const PARK := Rect2(251.75,-198.35,2.50,4.70)

static func wetness(p: Vector2) -> float:
    var q := (p-MUD)/Vector2(12.5,15.2)
    var rim := q.length()+0.065*sin(p.x*0.49)*sin(p.y*0.78)
    return 1.0-smoothstep(0.58,1.08,rim)

static func footprint(p: Vector2) -> bool:
    var q := (p-SITE).abs()
    return q.x<34.0 and q.y<30.0

static func height(p: Vector2, base: float) -> float:
    var q := (p-SITE).abs()
    if q.x>59.0 or q.y>56.0:
        return base
    var w := 1.0-maxf(smoothstep(31.0,59.0,q.x),smoothstep(27.0,56.0,q.y))
    return lerpf(base,15.6-0.31*wetness(p),w)

static func tint(p: Vector2, base: Color) -> Color:
    var q := (p-SITE).abs()
    if q.x>35.0 or q.y>33.0:
        return base
    var m := wetness(p)
    var grain := sin(p.x*1.6+p.y*0.58)*sin(p.y*2.7-p.x*0.48)
    var sand := Color("#a18767").lightened(grain*0.095)
    var silt := Color("#614032").darkened(0.36*m+grain*0.10)
    var w := 1.0-maxf(smoothstep(24.0,35.0,q.x),smoothstep(20.0,33.0,q.y))
    return base.lerp(sand.lerp(silt,smoothstep(0.02,0.65,m)),w)
