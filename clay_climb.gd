extends RefCounted
## Location shared by rendered color, physics contact and the free-roam map.
const X := -344.0
const CENTER := Vector2(X,550.0)
const WET := "WetClay"
const GRAVEL := "Gravel"
const ROCK := "Rock"

static func _rut_x(z: float) -> float:
    return sin((z-538.0)*0.115)*0.17

static func ruts(p: Vector2) -> float:
    var d := absf(absf(p.x-X-_rut_x(p.y))-0.79)
    var scale := smoothstep(532.0,539.0,p.y)*(1.0-smoothstep(566.0,575.0,p.y))
    return (1.0-smoothstep(0.18,0.61,d))*scale

static func footprint(p: Vector2) -> bool:
    return absf(p.x-X)<11.0 and p.y>=516.0 and p.y<=578.0

static func _wet_edge(z: float) -> float:
    return -0.06+smoothstep(539.5,545.0,z)*2.18

static func classify(p: Vector2, fallback: String) -> String:
    if absf(p.x-X)>7.8 or p.y<521.0 or p.y>574.0:
        return fallback
    var u := p.x-X
    if p.y>550.0 and p.y<569.0 and u>4.65:
        return ROCK
    if u<-2.4 or u>_wet_edge(p.y) or p.y<531.0 or p.y>569.0:
        return GRAVEL
    return WET

static func height(p: Vector2, nominal: float) -> float:
    var dx := absf(p.x-X)
    if dx>35.0 or p.y<508.0 or p.y>614.0:
        return nominal
    var strength := (1.0-smoothstep(8.7,35.0,dx))*smoothstep(509.0,530.0,p.y)*(1.0-smoothstep(576.0,614.0,p.y))
    var rise := p.y-538.0
    var ramp := (clampf(rise,0.0,26.0)+0.75*smoothstep(-2.0,3.0,rise)-0.75*smoothstep(23.0,28.0,rise))*0.184
    var crossfall := clampf((p.x-X)*0.022,-0.24,0.24)
    var rut_wall := ruts(p)*0.17
    return lerpf(nominal,3.62+ramp+crossfall-rut_wall,strength)

static func tint(p: Vector2, normal: Color) -> Color:
    var profile := classify(p,"")
    if profile.is_empty():
        return normal
    var shade := 0.53+0.28*sin(p.x*7.9+p.y*11.3)+0.12*cos(p.x*13.9-p.y*1.7)
    var finish := Color("#6a4b37").lerp(Color("#986c4c"),shade).darkened(0.30*ruts(p))
    if profile == GRAVEL:
        finish = Color("#908579").lerp(Color("#b9a98b"),shade)
    elif profile == ROCK:
        finish = Color("#747b78").lerp(Color("#b3b0a1"),shade)
    var feather := (1.0-smoothstep(6.7,7.8,absf(p.x-X)))*smoothstep(521.0,525.0,p.y)*(1.0-smoothstep(570.0,574.0,p.y))
    return normal.lerp(finish,feather)
