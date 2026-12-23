extends RefCounted
## A carved shark for the temple: one smooth mesh, built once. The unit is the length of the body
## from the snout to the root of the tail, so the scale of a statue is its length in metres.
## The snout looks along +z. Dark grooves (mouth, gill slits) are vertex colours; the eyes are
## separate gold balls, see `eye()`.
const RING := 14                       # points round the body
const GROOVE := Color(0.42,0.42,0.42)
const NOSE_Z := 0.40                   # the statue's origin lies this far behind the snout
const BUST_END := 0.37                 # a bust is cut here and its origin is in the cut
## Stations of the body: distance from the snout, half-height, half-width, lift of the middle line.
const BODY: Array[Vector4] = [
    Vector4(0.0,0.004,0.004,0.0),
    Vector4(0.025,0.027,0.031,-0.003),
    Vector4(0.07,0.049,0.055,-0.006),
    Vector4(0.14,0.071,0.073,-0.006),
    Vector4(0.23,0.088,0.082,-0.004),
    Vector4(0.33,0.096,0.085,0.0),
    Vector4(0.45,0.093,0.079,0.004),
    Vector4(0.57,0.079,0.065,0.008),
    Vector4(0.69,0.059,0.047,0.012),
    Vector4(0.79,0.039,0.031,0.016),
    Vector4(0.87,0.025,0.021,0.020),
    Vector4(0.93,0.018,0.023,0.022),
    Vector4(0.96,0.012,0.014,0.023),
]
static var _statue: ArrayMesh
static var _bust: ArrayMesh

## The whole shark with a swept tail.
static func statue() -> ArrayMesh:
    if _statue == null:
        _statue = _build(false)
    return _statue

## The head and shoulders, to stand out of a wall.
static func bust() -> ArrayMesh:
    if _bust == null:
        _bust = _build(true)
    return _bust

## Where an eye sits, in the frame of the statue (`cut` false) or of the bust.
static func eye(side: float, cut := false) -> Vector3:
    return _skin(0.09,deg_to_rad(20.0),side,0.0 if cut else 1.0,0.004)-Vector3(0,0,0.0 if not cut else NOSE_Z-BUST_END)

static func _station(u: float) -> Vector4:
    for i in range(1,BODY.size()):
        if u <= BODY[i].x or i == BODY.size()-1:
            var a := BODY[maxi(i-2,0)]
            var b := BODY[i-1]
            var c := BODY[i]
            var d := BODY[mini(i+1,BODY.size()-1)]
            var t := clampf((u-b.x)/(c.x-b.x),0.0,1.0)
            return Vector4(u,cubic_interpolate(b.y,c.y,a.y,d.y,t),cubic_interpolate(b.z,c.z,a.z,d.z,t),cubic_interpolate(b.w,c.w,a.w,d.w,t))
    return BODY[0]

## The middle line: the tail of a statue swings to one side, like a fish that swims.
static func _middle(u: float, bend: float) -> Vector3:
    var back := maxf(u-0.34,0.0)/0.66
    return Vector3(0.085*bend*back*back,_station(u).w,NOSE_Z-u)

## A point of the skin: `angle` is 0 at the flank and PI/2 on the back; `side` is 1 on the left.
static func _skin(u: float, angle: float, side: float, bend: float, out := 0.0) -> Vector3:
    var s := _station(u)
    var up := sin(angle)
    # The belly is flatter than the back.
    return _middle(u,bend)+Vector3(side*(s.z+out)*cos(angle),(s.y+out)*up*(1.0 if up > 0.0 else 0.84),0.0)

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
    for p: Vector3 in [a,b,c]:
        st.set_color(tint)
        st.add_vertex(p)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
    _tri(st,a,b,c,tint)
    _tri(st,a,c,d,tint)

static func _shade(angle: float) -> Color:
    var light := 0.9+0.1*clampf(-sin(angle)*1.4,0.0,1.0)
    return Color(light,light,light)

## A thin blade: `a` and `b` are the front and the back of its root, `tip` its point.
## The leading edge bulges forward, the trailing edge is hollow, as on a shark's fin.
static func _fin(st: SurfaceTool, a: Vector3, b: Vector3, tip: Vector3, thick: float, hollow := 0.22, bulge := 0.1) -> void:
    var chord := b-a
    var flat := chord.cross(tip-a).normalized()
    var across := 5
    var along := 5
    var grid: Array = [[],[]]
    for face in 2:
        for j in along+1:
            var v := float(j)/along
            var lead := a.lerp(tip,v)-chord*bulge*sin(PI*v)
            var trail := b.lerp(tip,v)-chord*hollow*sin(PI*v)
            for i in across+1:
                var s := float(i)/across
                var swell := thick*pow(1.0-v,0.7)*pow(sin(PI*s),0.6)
                grid[face].append(lead.lerp(trail,s)+flat*swell*(1.0 if face == 0 else -1.0))
    for face in 2:
        for j in along:
            for i in across:
                var k := j*(across+1)+i
                var p: Vector3 = grid[face][k]
                var q: Vector3 = grid[face][k+1]
                var r: Vector3 = grid[face][k+across+2]
                var s: Vector3 = grid[face][k+across+1]
                if face == 0:
                    _quad(st,p,s,r,q,Color(0.93,0.93,0.93))
                else:
                    _quad(st,p,q,r,s,Color(0.93,0.93,0.93))

## A dark groove that follows the skin from one point to the next.
static func _groove(st: SurfaceTool, line: Array[Vector3], wide: Vector3) -> void:
    for i in line.size()-1:
        _quad(st,line[i]-wide,line[i+1]-wide,line[i+1]+wide,line[i]+wide,GROOVE)
        _quad(st,line[i]-wide,line[i]+wide,line[i+1]+wide,line[i+1]-wide,GROOVE)

static func _build(cut: bool) -> ArrayMesh:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var bend := 0.0 if cut else 1.0
    var last := BUST_END if cut else 0.96
    var rows := 11 if cut else 24
    var shift := Vector3(0,0,-(NOSE_Z-BUST_END)) if cut else Vector3.ZERO
    # The body: rings from the snout back, denser at the head.
    var rings: Array = []
    for j in rows+1:
        var u := last*pow(float(j)/rows,1.35)
        var ring: Array[Vector3] = []
        for i in RING:
            var angle := TAU*i/RING
            ring.append(_skin(maxf(u,0.004),angle,1.0,bend)+shift)
        rings.append(ring)
    for j in rows:
        for i in RING:
            var n := (i+1)%RING
            var tint := _shade(TAU*(i+0.5)/RING)
            _quad(st,rings[j][i],rings[j][n],rings[j+1][n],rings[j+1][i],tint)
    var snout := _middle(0.0,bend)+shift
    var end := _middle(last,bend)+shift
    for i in RING:
        var n := (i+1)%RING
        _tri(st,snout,rings[0][n],rings[0][i],_shade(TAU*(i+0.5)/RING))
        if not cut:
            _tri(st,end,rings[rows][i],rings[rows][n],Color.WHITE)
    # The mouth: a crescent under the snout.
    var mouth: Array[Vector3] = []
    for k in 13:
        var t := (k-6)/6.0
        var angle := -PI*0.5+t*deg_to_rad(66.0)
        mouth.append(_skin(0.058+0.07*t*t,angle,1.0,bend,0.0035)+shift)
    _groove(st,mouth,Vector3(0,0,0.0045))
    # Five gill slits on each flank.
    for side: float in [-1.0,1.0]:
        for g in 5:
            var u := 0.205+g*0.021
            var slit: Array[Vector3] = []
            for k in 5:
                var angle := deg_to_rad(-34.0+k*17.0+g*2.0)
                slit.append(_skin(u+0.006*sin(k*0.8),angle,side,bend,0.003)+shift)
            _groove(st,slit,Vector3(0,0,0.0032))
    if not cut:
        var top := func(u: float) -> Vector3: return _skin(u,PI*0.5,1.0,bend,-0.006)
        var under := func(u: float) -> Vector3: return _skin(u,-PI*0.5,1.0,bend,-0.006)
        # First dorsal fin, tall and swept back.
        _fin(st,top.call(0.345),top.call(0.50),_middle(0.555,bend)+Vector3(0,0.245,0),0.011,0.24,0.1)
        # Second dorsal and anal fins.
        _fin(st,top.call(0.725),top.call(0.775),_middle(0.80,bend)+Vector3(0,0.082,0),0.005)
        _fin(st,under.call(0.745),under.call(0.79),_middle(0.815,bend)+Vector3(0,-0.064,0),0.005)
        for side: float in [-1.0,1.0]:
            # Long sickle pectoral fins.
            var root := _skin(0.255,deg_to_rad(-38.0),side,bend,-0.008)
            var heel := _skin(0.365,deg_to_rad(-40.0),side,bend,-0.008)
            _fin(st,root,heel,_middle(0.50,bend)+Vector3(side*0.255,-0.125,0),0.009,0.26,0.08)
            # Small pelvic fins.
            _fin(st,_skin(0.60,deg_to_rad(-62.0),side,bend,-0.005),_skin(0.655,deg_to_rad(-62.0),side,bend,-0.005),_middle(0.685,bend)+Vector3(side*0.075,-0.085,0),0.005)
        # The tail: a tall upper lobe and a shorter lower one, both hollow behind.
        var fork := _middle(0.972,bend)
        _fin(st,top.call(0.905),fork,_middle(1.075,bend)+Vector3(0.012,0.215,0),0.008,0.2,0.07)
        _fin(st,under.call(0.915),fork,_middle(1.02,bend)+Vector3(0.008,-0.15,0),0.008,0.2,0.07)
    st.generate_normals()
    return st.commit()
