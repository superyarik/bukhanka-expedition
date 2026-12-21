extends RefCounted

const PAD := Rect2(237.0,137.0,106.0,89.0)
const CENTER := Vector2(290.0,181.5)
const ENTRY := Vector2(290.0,137.0)
const ELEVATION := 20.1

static func footprint(p: Vector2) -> bool:
    return PAD.grow(12.0).has_point(p)

static func height(p: Vector2, base: float) -> float:
    var overshoot := ((p-CENTER).abs()-PAD.size*0.5).max(Vector2.ZERO)
    if overshoot.x > 36.0 or overshoot.y > 42.0:
        return base
    var w := 1.0-maxf(smoothstep(3.0,36.0,overshoot.x),smoothstep(3.0,42.0,overshoot.y))
    return lerpf(base,ELEVATION,w)

static func tint(p: Vector2, base: Color) -> Color:
    var q := (p-CENTER).abs()-PAD.size*0.5
    var m := 1.0-smoothstep(-1.7,4.0,maxf(q.x,q.y))
    var grain := sin(p.x*0.59+p.y*0.39)*sin(p.y*0.73-p.x*0.27)
    var asphalt := Color("#3d4249").lerp(Color("#555b60"),0.45+grain*0.23)
    return base.lerp(asphalt,m)

static func enabled_at(p: Vector2, was_inside: bool) -> bool:
    return PAD.grow(1.7 if was_inside else -0.5).has_point(p)
