extends RefCounted
## Site coordinates and collision/profile contract; local -Z points into the garage (+X world).
const MOUTH := Vector2(478.0,341.0)
const FLOOR_Y := 44.0
const FLOOR_TOP := FLOOR_Y+0.055
const YAW := -PI/2.0
const CLEAR_HALF_WIDTH := 7.0
const CLEAR_DEPTH := 26.0
const BRANCH := [Vector2(429,341),Vector2(443,341),Vector2(465,341),Vector2(478,341)]
const BRANCH_BOUNDS := Rect2(414,323,80,36)
const SITE_BOUNDS := Rect2(412,306,116,70)
const POI := {"id":"mountain_hangar","name":"Горный ангар","map_name":"Горный ангар","x":478.0,"z":341.0,"radius":31.0,"color":Color("#b7c8c0"),"hint":"Бетонный ангар в скале · две машины 8×8"}
const SLOT_LOCAL := [Vector3(-3.55,0,-18.0),Vector3(3.55,0,-18.0)]
const VISITOR_LOCAL := Vector3(0,0,9.0)

static func root_transform() -> Transform3D:
    return Transform3D(Basis(Vector3.UP,YAW),Vector3(MOUTH.x,FLOOR_TOP,MOUTH.y))

static func world_at(p: Vector3) -> Vector3:
    return root_transform()*p

static func slot_transform(i: int) -> Transform3D:
    var tr := root_transform()
    return Transform3D(tr.basis,tr*SLOT_LOCAL[clampi(i,0,1)])

static func visitor_transform() -> Transform3D:
    var tr := root_transform()
    return Transform3D(tr.basis,tr*VISITOR_LOCAL)

static func footprint(p: Vector2) -> bool:
    return (p.x>=422.0 and p.x<471.0 and absf(p.y-MOUTH.y)<11.0) or (p.x>=461.0 and p.x<525.0 and absf(p.y-MOUTH.y)<31.5)

static func has_gravel(p: Vector2) -> bool:
    return p.x>=428.0 and p.x<516.0 and absf(p.y-MOUTH.y)<8.6

static func shape_height(p: Vector2, height: float) -> float:
    if not SITE_BOUNDS.has_point(p):
        return height
    var d := absf(p.y-MOUTH.y)
    # Take the fork off the diagonal road at its existing gradual rise, then flatten a
    # full-width apron and the slab under the vault. No height-field terrain bridges the mouth.
    var bank := 1.0-smoothstep(8.7,22.0,d)
    var blend := smoothstep(423.0,441.0,p.x) * (1.0-smoothstep(505.5,524.0,p.x))
    var ramp := lerpf(39.15,FLOOR_Y,smoothstep(424.0,466.0,p.x))
    return lerpf(height,ramp,bank*blend)

static func tint(p: Vector2, c: Color) -> Color:
    if not SITE_BOUNDS.has_point(p):
        return c
    var d := absf(p.y-MOUTH.y)
    var apron := (1.0-smoothstep(6.6,13.8,d))*smoothstep(426.0,438.0,p.x)*(1.0-smoothstep(506.0,513.0,p.x))
    var fleck := 0.21*sin(p.x*1.04+p.y*.23)+0.15*sin(p.x*.62-p.y*.94)
    var shadow := Color("#837c6a").lerp(Color("#b0a994"),0.54+fleck)
    return c.lerp(shadow,apron*0.92)

static func return_transform() -> Transform3D:
    # Toward the road, clear of the main driving lane and the two indoor bays.
    return Transform3D(Basis(Vector3.UP,PI/2.0),Vector3(467.0,FLOOR_TOP,346.0))
