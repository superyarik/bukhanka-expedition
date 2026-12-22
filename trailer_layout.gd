extends RefCounted
## Park points refer to the centre of a trailer axle; the tongue points +Z.
const PAD := Rect2(184.0,333.0,112.0,94.0)
const CENTER := Vector2(240.0,380.0)
const ELEVATION := 13.60
const PARKS := [Vector2(204.0,354.0),Vector2(218.0,354.0),Vector2(232.0,354.0),Vector2(246.0,354.0)]
## Reversing bays, open to -Z: x of the axes, half width, z of the open and the closed end, and the cones
## at the entrance (distance from the axis along x, z).
const REVERSE_BAYS_X: Array[float] = [200.0,214.0,228.0]
const REVERSE_HALF := 3.1
const REVERSE_FRONT_Z := 393.0
const REVERSE_BACK_Z := 408.5
const REVERSE_CONE := Vector2(3.14,392.65)
const BRANCH := [Vector2(225.0,284.0),Vector2(228.0,313.0),Vector2(236.0,333.0),Vector2(238.0,347.0)]
const BRANCH_BOUNDS := Rect2(205.0,265.0,54.0,101.0)
const POI := {"id":"trailer_yard","name":"Полигон прицепов","map_name":"Полигон прицепов","x":240.0,"z":380.0,"radius":56.0,"color":Color("#ecb96b"),"hint":"Сцепка прицепов · задний ход, сквозной проезд и змейка"}
const HEIGHT_BOUNDS := Rect2(144.0,269.0,192.0,201.0)

static func branch_distance(p: Vector2) -> float:
    if not BRANCH_BOUNDS.has_point(p):
        return 30.0
    var best := 30.0
    for i: int in range(BRANCH.size()-1):
        var a: Vector2 = BRANCH[i]
        var b: Vector2 = BRANCH[i+1]
        var delta := b-a
        var f := clampf((p-a).dot(delta)/delta.length_squared(),0.0,1.0)
        best = minf(best,p.distance_to(a+delta*f))
    return best

static func footprint(p: Vector2) -> bool:
    return PAD.grow(12.0).has_point(p) or (p.y>=277.0 and p.y<=344.0 and branch_distance(p)<12.0)

static func height(p: Vector2, base: float) -> float:
    if not HEIGHT_BOUNDS.has_point(p):
        return base
    var edge := ((p-CENTER).abs()-PAD.size*0.5).max(Vector2.ZERO)
    var level := 1.0-maxf(smoothstep(2.0,38.0,edge.x),smoothstep(2.0,41.0,edge.y))
    var result := lerpf(base,ELEVATION,level)
    if p.y>333.0:
        return result
    var width := 1.0-smoothstep(5.2,15.2,branch_distance(p))
    var at_road := smoothstep(279.0,291.0,p.y)
    # Surveyed road junction ~11.35 m. Climb gently and join the same flat physical mesh.
    var ramp := lerpf(11.35,ELEVATION,smoothstep(284.0,328.0,p.y))
    return lerpf(result,ramp,width*at_road)

static func tint(p: Vector2, base: Color) -> Color:
    if not HEIGHT_BOUNDS.has_point(p):
        return base
    var band := (p-CENTER).abs()-PAD.size*0.5
    var apron := 1.0-smoothstep(-1.5,4.0,maxf(band.x,band.y))
    var stones := sin(p.x*.62+p.y*.46)*sin(p.y*.82-p.x*.21)
    var ink := Color("#4b4d4a").lerp(Color("#6d6c61"),.40+stones*.16)
    var track := 1.0-smoothstep(3.9,8.9,branch_distance(p))
    var gravel := Color("#81755e").lerp(Color("#a69b83"),.48+.12*stones)
    return base.lerp(gravel,track*.84).lerp(ink,apron)

static func on_apron(p: Vector2) -> bool:
    return PAD.has_point(p)
