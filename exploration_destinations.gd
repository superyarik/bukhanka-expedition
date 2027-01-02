extends Node3D
const Layout = preload("res://exploration_layout.gd")
const GarageLayout = preload("res://garage_fleet.gd")
const SteamEngine = preload("res://steam_engine.gd")
var terrain: Node3D
var categories: Dictionary = {}
var current := ""
var water_clock := 0.0
var ripple_nodes: Array[MeshInstance3D] = []
const DARK := Color("#3d4244")
const STEEL := Color("#5e676a")
const WOOD := Color("#806653")
const CREAM := Color("#d9c897")
const AMBER := Color("#d59a55")
const RED := Color("#854840")
const MOSS := Color("#607166")
const TRACK_Z := 637.0
const RAIL_Z := .805 # from the axis of the track: 1.52 m between the heads

func count_category(id: String) -> int:
    return int(categories.get(id,0))

func _mark() -> void:
    categories[current] = count_category(current)+1

func build(course: Node3D) -> void:
    terrain = course
    current="town"; _town()
    current="obstacle"; _obstacles()
    current="ford"; _ford()
    current="quarry"; _quarry()
    current="rail"; _station()
    current=""
    _sign(10.0,12.0,"ПОЛИГОН  →",0.0,AMBER,2.7)
    _sign(-7.0,13.0,"←  СЕВЕРНЫЙ • КАРЬЕР",0.0,MOSS,3.8)
    _sign(333.0,74.0,"КАМЕННЫЙ БРОД  →",1.3,Color("#4f9094"),3.2)
    _sign(181.0,56.0,"КАРТОННЫЙ ГОРОДОК",0.0,Color("#a37148"),3.65)
    _sign(224.0,-117.0,"ГРЯЗЬ И АВТОМОЙКА",0.0,Color("#4c857f"),3.65)
    _sign(146.0,580.0,"СТАНЦИЯ ТИХАЯ  →",0.27,Color("#81778b"),3.3)

func _height(x: float,z: float) -> float:
    return terrain.sample(x,z)

func _pos(x: float,z: float,dy: float=0.0) -> Vector3:
    return Vector3(x,_height(x,z)+dy,z)

func _box(p: Vector3,d: Vector3,c: Color,yaw: float=0.0) -> void:
    terrain._put("box",p,d,c,yaw)

func _cyl(p: Vector3,d: Vector3,c: Color,yaw: float=0.0) -> void:
    terrain._put("cylinder",p,d,c,yaw)

func _block(p: Vector3,d: Vector3,yaw: float=0.0) -> void:
    terrain._block(p,d,yaw)

func _sign(x: float,z: float,label: String,yaw: float,c: Color,width: float=3.0) -> void:
    var at := _pos(x,z)
    var side := Vector3.RIGHT.rotated(Vector3.UP,yaw)
    var normal := Vector3.BACK.rotated(Vector3.UP,yaw)
    for sx: float in [-0.38,0.38]:
        _box(at+side*(sx*width)+Vector3.UP*0.71,Vector3(0.10,2.2,0.10),WOOD,yaw) # 0.39 m into the ground
    _box(at+Vector3.UP*1.68,Vector3(width,0.56,0.13),DARK,yaw)
    _box(at+Vector3.UP*1.68,Vector3(width-0.09,0.46,0.149),c,yaw)
    for sign_v: float in [-1,1]:
        var l := Label3D.new()
        l.text = label
        l.font_size = 34
        l.pixel_size = minf(0.005,0.0040*width/maxf(2.0,float(label.length())*0.195))
        l.outline_size=3
        l.modulate=Color("#fff4d7")
        l.position=at+Vector3.UP*1.67+normal*sign_v*.081
        l.rotation.y=yaw if sign_v>0.0 else yaw+PI
        l.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        add_child(l)

func _street(x: float,z: float,sx: float,sz: float) -> void:
    # Thin, nearly flush asphalt collision so tyre behavior agrees with the visual streets.
    var p := Vector3(x,-28.158,z)
    var dims := Vector3(sx,0.10,sz)
    var body := StaticBody3D.new()
    body.position=p
    body.add_to_group("Road")
    var c := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size=dims
    c.shape=shape
    body.add_child(c)
    add_child(body)
    _box(p,dims,Color("#585a58"))

func _lamp(x: float,z: float,side: float=1.0) -> void:
    var p := _pos(x,z)
    _box(p+Vector3.UP*1.525,Vector3(.095,3.25,.095),STEEL)
    _box(p+Vector3.UP*3.13+Vector3(side*.31,0,0),Vector3(.69,.09,.11),STEEL)
    _box(p+Vector3.UP*3.06+Vector3(side*.61,0,0),Vector3(.39,.15,.23),DARK)
    _box(p+Vector3.UP*2.99+Vector3(side*.61,0,0),Vector3(.27,.025,.17),Color("#e9d8a8"))

func _house(x: float,z: float,sx: float,sz: float,yaw: float,idx: int) -> void:
    var p := _pos(x,z)
    var walls: Array[Color] = [Color("#ac9272"),Color("#7e9290"),Color("#a7836f"),Color("#bbb9a1"),Color("#89846e"),Color("#938c91")]
    var wall := walls[idx % walls.size()]
    var h := 3.25 + float(idx%3)*0.82
    var roof := RED if idx%3==0 else DARK
    _box(p+Vector3.UP*.17,Vector3(sx+.31,.39,sz+.29),STEEL,yaw)
    _box(p+Vector3.UP*(h*.5+.2),Vector3(sx,h,sz),wall,yaw)
    # Seat the roof through the wall top; equal planes used to flicker at the eaves.
    # Lift the ridge by the same amount to preserve the building silhouette.
    const SEAT := .17
    terrain.put_solid_gable(p+Vector3.UP*(h+.20-SEAT),Vector3(sx+.72,1.54+SEAT,sz+.78),roof,yaw)
    _block(p+Vector3.UP*(h*.5+.08),Vector3(sx,h+.24,sz),yaw)
    # The door takes the place of one window of the lower row, so both rows stay in line.
    const DOOR := .18
    for z_side: float in [-1,1]:
        for u: float in [-.33,-.105,DOOR,.36]:
            for row in (2 if h>4.0 else 1):
                if z_side<0.0 and row==0 and u==DOOR: continue
                var local := Vector3(sx*u,1.53+row*1.64,z_side*(sz*.5+.040))
                _box(p+local.rotated(Vector3.UP,yaw),Vector3(1.05,1.08,.085),DARK,yaw)
                _box(p+(local+Vector3(0,0,z_side*.053)).rotated(Vector3.UP,yaw),Vector3(.81,.87,.029),Color("#a6bac0") if (idx+row)%3 else CREAM,yaw)
    var door := Vector3(sx*DOOR,.955,-sz*.5-.085).rotated(Vector3.UP,yaw) # 3 cm before the plinth, down to the ground
    _box(p+door,Vector3(.95,1.96,.18),WOOD,yaw)
    _box(p+Vector3(sx*.16,h+.89,sz*.25).rotated(Vector3.UP,yaw),Vector3(.51,1.19,.47),RED,yaw)
    _mark()

func _garage(x: float,z: float) -> void:
    var p := _pos(x,z)
    var box_color := Color("#8b8b7b")
    _box(p+Vector3.UP*.050,Vector3(10.2,.11,9.3),Color("#7b7b70"))
    for s: float in [-1,1]:
        var at := p+Vector3(s*4.9,1.62,0)
        _box(at,Vector3(.34,3.25,8.8),box_color)
        _block(at,Vector3(.34,3.25,8.8))
    var parking := GarageLayout.PARKING_OFFSET
    var shell_width := parking+GarageLayout.PARKING_HALF_WIDTH+5.0
    var center := (shell_width-10.0)*0.5
    var parking_wall := p+Vector3(shell_width-5.0,1.62,0)
    _box(parking_wall,Vector3(.34,3.25,8.8),box_color)
    _block(parking_wall,Vector3(.34,3.25,8.8))
    _box(p+Vector3(parking,0.050,0),Vector3(4.0,.11,9.3),Color("#727b75"))
    _box(p+Vector3(center,1.64,4.27),Vector3(shell_width,3.3,.33),box_color)
    _block(p+Vector3(center,1.64,4.27),Vector3(shell_width,3.3,.33))
    _box(p+Vector3(center,3.37,0),Vector3(shell_width+.3,.28,9.14),DARK)
    _block(p+Vector3(center,3.37,0),Vector3(shell_width+.3,.28,9.14))
    _box(p+Vector3(parking,3.09,-4.41),Vector3(4.16,.38,.20),MOSS)
    _box(p+Vector3(0,3.09,-4.41),Vector3(10.1,.38,.20),RED)
    for i in 4:
        _box(p+Vector3(-3.3+i*2.15,0.012,-5.7),Vector3(.10,.048,2.0),CREAM)

    _mark()

func _town() -> void:
    for z: float in [-125,-91,-60]:
        _street(-376.5,z,107.0,7.8)
        for i in range(-10,11):
            var x := -375.0+4.8*i
            if absf(x+389.0)<6.0 or absf(x+430.0)<4.0 or absf(x+323.0)<4.0: continue
            _box(Vector3(x,-28.097,z),Vector3(2.27,0.016,0.11),CREAM)
    for x: float in [-430,-389,-323]:
        _street(x,-92.0,7.4,109.0)
    var i := 0
    for z: float in [-142,-108,-74,-45]:
        for x: float in [-415,-400,-369,-341]:
            if (z==-108 and x==-369.0) or (z==-74 and (x==-369.0 or x==-341.0)):
                continue
            # The road from the hutor comes in past this corner: its house stands 5 m aside.
            var aside := Vector2(-5.0,-2.2) if x==-400.0 and z==-45.0 else Vector2.ZERO
            _house(x+aside.x,z+aside.y,7.8+float(i%3)*1.12,6.6+float(i%2)*1.2,0.0 if z < -89 else PI,i)
            i+=1
    _garage(-369,-108)
    _sign(-321,-95,"ПОСЁЛОК СЕВЕРНЫЙ",PI*.5,MOSS,4.1)
    _sign(-393.7,-108,"МАГАЗИН",PI*.5,RED,2.80) # along the street, before the side wall of the shop
    _sign(-356,-81,"ПЛОЩАДЬ",0.0,MOSS,2.50)
    _box(_pos(-354,-74,.013),Vector3(25.0,.030,16.3),Color("#8e8b7c"))
    var fountain := _pos(-354,-74)
    _cyl(fountain+Vector3.UP*.20,Vector3(3.9,.40,3.9),Color("#b1ac9d"))
    _cyl(fountain+Vector3.UP*.412,Vector3(3.26,.05,3.26),Color("#507d83"))
    _cyl(fountain+Vector3.UP*.53,Vector3(.59,1.2,.59),CREAM)
    _block(fountain+Vector3.UP*.21,Vector3(3.6,.41,3.6))
    for j in 6:
        var x := -422.0+17.0*j
        for z: float in [-85.4,-130.7,-54.4]:
            _lamp(x,z)
        var bx := -363.5+3.4*j
        _box(_pos(bx,-68.5,.43),Vector3(1.3,.15,.42),WOOD)
        _box(_pos(bx,-68.65,.21),Vector3(.94,.38,.12),DARK)
    terrain._birch(_pos(-364,-76),4.6)
    terrain._birch(_pos(-344,-76),4.2)

func _ramp(x: float,z0: float,width: float,profile: Array[Vector2],tilt: float,c: Color) -> void:
    var grid := PackedVector3Array()
    var colors := PackedColorArray()
    var faces := PackedInt32Array()
    for i in profile.size():
        var section := profile[i]
        var z := z0+section.x
        for j in 3:
            var x0 := x + (j-1)*width*.5
            var y := _height(x0,z)+section.y+0.036 + (j-1)*tilt*clampf(section.y*3.0,0.0,1.0)
            grid.append(Vector3(x0,y,z))
            colors.append(c.lightened(0.08 if j==1 else 0.0))
        if i>0:
            var k := i*3-3
            faces.append_array(PackedInt32Array([k,k+1,k+3,k+1,k+4,k+3,k+1,k+2,k+4,k+2,k+5,k+4]))
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = grid
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = faces
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    var mat := StandardMaterial3D.new()
    mat.vertex_color_use_as_albedo=true
    mat.roughness=0.95
    mesh.surface_set_material(0,mat)
    var n := MeshInstance3D.new()
    n.mesh=mesh
    n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(n)
    var b:= StaticBody3D.new()
    b.add_to_group("Dirt")
    var col:= CollisionShape3D.new()
    col.shape=mesh.create_trimesh_shape()
    b.add_child(col)
    add_child(b)
    _mark()

func _big_gate(x: float,z: float,label: String,c: Color) -> void:
    var p := _pos(x,z)
    for sign_v: float in [-1,1]:
        _box(p+Vector3(sign_v*3.55,1.48,0),Vector3(.25,3.96,.27),c)
        _box(p+Vector3(sign_v*3.55,-.07,0),Vector3(.6,.86,.55),DARK) # half a metre into the ground
    _box(p+Vector3.UP*3.38,Vector3(7.36,.40,.22),DARK)
    var l := Label3D.new()
    l.text=label
    l.font_size=42
    l.pixel_size=.0076
    l.position=p+Vector3(0,3.39,-.13)
    l.rotation.y=PI
    l.modulate=CREAM
    l.outline_size=3
    add_child(l)

func _obstacles() -> void:
    _big_gate(148,18,"ПОЛОСА ИСПЫТАНИЙ",AMBER)
    _sign(157,24,"ОБЪЕЗД  →",0.0,RED,2.35)
    _sign(141,29,"1  •  РАМПА",PI,WOOD,2.50)
    _ramp(148,29,5.8,[Vector2(0,0),Vector2(2,.24),Vector2(4,.59),Vector2(7,.62),Vector2(10,.33),Vector2(13,0)],0.0,Color("#9a7954"))
    _sign(141,44,"2  •  ГРЕБЁНКА",PI,WOOD,2.85)
    _ramp(148,44,5.8,[Vector2(0,0),Vector2(2,.38),Vector2(4,.05),Vector2(6,.43),Vector2(8,.06),Vector2(10,.39),Vector2(13,0)],.11,Color("#8e7861"))
    _sign(141,60,"3  •  КОСОГОР",PI,WOOD,2.65)
    _ramp(148,59,5.9,[Vector2(0,0),Vector2(3,.24),Vector2(6,.37),Vector2(12,.38),Vector2(16,.21),Vector2(19,0)],.33,Color("#a08560"))
    _sign(141,80,"4  •  НАСТИЛ",PI,WOOD,2.56)
    _ramp(148,80,5.6,[Vector2(0,0),Vector2(3,.23),Vector2(5,.41),Vector2(11,.41),Vector2(15,.20),Vector2(18,0)],0.0,Color("#77756b"))
    for i in 9:
        var z := 85.0+float(i)*.67
        _box(_pos(148,z,.443),Vector3(5.43,.032,.069),WOOD)
    _sign(141,99,"5  •  БУГРЫ",PI,WOOD,2.5)
    _ramp(148,98,5.9,[Vector2(0,0),Vector2(2.1,.16),Vector2(4.0,.45),Vector2(6.6,.21),Vector2(9.2,.50),Vector2(12,0)],-.23,Color("#9b835f"))
    _big_gate(148,113,"КРУГ ЗАВЕРШЁН",MOSS)
    for i in 19:
        var z := 21.0+i*4.9
        for x: float in [144.22,151.78,158.6]:
            _box(_pos(x,z,.14),Vector3(.16,.88,.16),AMBER if x<153 else CREAM)
            _box(_pos(x,z,.44),Vector3(.17,.074,.17),DARK)

func _ford() -> void:
    var axis := PackedVector2Array()
    var last := roundi(2.0*Layout.FLOOD_REACH/Layout.FLOOD_STEP)
    for i in last+1:
        var x := Layout.FORD.x-Layout.FLOOD_REACH+float(i)*Layout.FLOOD_STEP
        axis.append(Vector2(x,Layout.flood_axis(x)))
    var along: PackedFloat32Array = terrain.Fords.along(axis)
    var verts := PackedVector3Array()
    var uv := PackedVector2Array()
    var indices := PackedInt32Array()
    for i in last+1:
        var x := axis[i].x
        var mid := axis[i].y
        var width := Layout.flood_width(x)
        verts.append(Vector3(x,Layout.WATER-.006,mid-width))
        verts.append(Vector3(x,Layout.WATER-.006,mid+width))
        var share := along[i]/along[-1] if terrain.fords != null else float(i)/36.0 # the old shader counts in sections
        uv.append(Vector2(share,0))
        uv.append(Vector2(share,1))
        if i>0:
            var a := i*2-2
            indices.append_array(PackedInt32Array([a,a+1,a+2,a+1,a+3,a+2]))
    var arr := []
    arr.resize(Mesh.ARRAY_MAX)
    arr[Mesh.ARRAY_VERTEX]=verts; arr[Mesh.ARRAY_TEX_UV]=uv; arr[Mesh.ARRAY_INDEX]=indices
    var m := ArrayMesh.new()
    m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
    var n:=MeshInstance3D.new()
    n.name="StoneFord"
    n.mesh=m
    n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(n)
    if terrain.fords != null:
        terrain.fords.bind_ford(&"stone",n,along[-1],terrain.profile,verts)
    else:
        n.material_override=_old_water()
    _sign(479,42,"БРОД  •  МАЛЫЙ ХОД",PI,Color("#4f8586"),3.4)
    _sign(479,89,"БРОД  •  МАЛЫЙ ХОД",0.0,Color("#4f8586"),3.4)
    for z: float in [50,55,61,68,74,79]:
        for x: float in [460.6,475.4]:
            var y := maxf(_height(x,z),Layout.WATER-0.27)
            _box(Vector3(x,y+.51,z),Vector3(.14,1.42,.14),RED)
            _box(Vector3(x,y+.94,z),Vector3(.16,.23,.16),CREAM)
            _box(Vector3(x,y+.46,z),Vector3(.16,.17,.16),CREAM)
    # Stones along both shores, in the water and beside it, and reeds between them.
    for i in 38:
        var x := 412.5+i*3.0
        if absf(x-468.0) < 12.0: continue
        for sign_v: float in [-1,1]:
            var z := Layout.flood_axis(x)+sign_v*(Layout.flood_width(x)*.81+1.2*cos(i))
            var d := .35+.60*(.5+.5*sin(i*1.8))
            terrain._put("stone",Vector3(x,terrain.drawn_east(x,z)+d*.15,z),Vector3(d*1.42,d*.73,d),Color("#777a73"),i*.27)
            if i%4==0: _reeds(x,z-.19)
    # The water comes out from under a heap of stones and is lost under another one. No higher than half a metre:
    # they have no collider, a vehicle goes over them.
    for end: float in [-1,1]:
        for p: Vector3 in [Vector3(49.4,-3.4,.6),Vector3(50.2,2.7,.75),Vector3(51.0,-1.9,.8),Vector3(51.7,.9,.7),Vector3(52.4,-.5,.95),Vector3(52.9,2.0,.85),
            Vector3(53.5,-2.5,.7),Vector3(53.9,.6,.95),Vector3(54.6,-1.2,.85),Vector3(55.0,1.9,.6),Vector3(55.7,.1,.8),Vector3(56.6,-.8,.55)]:
            var x := Layout.FORD.x+end*p.x
            var z := Layout.flood_axis(x)+end*p.y
            terrain._put("stone",Vector3(x,terrain.drawn_east(x,z)+p.z*.08,z),Vector3(p.z*1.42,p.z*.8,p.z),Color("#777a73").darkened(.05*p.z),p.x)
        for p: Vector2 in [Vector2(49.3,3.6),Vector2(52.2,-2.9),Vector2(53.6,1.0),Vector2(56.6,1.4)]:
            _reeds(Layout.FORD.x+end*p.x,Layout.flood_axis(Layout.FORD.x+end*p.x)+end*p.y)
    _mark()

func _reeds(x: float,z: float) -> void:
    for t in 4:
        _box(Vector3(x+t*.21,terrain.drawn_east(x+t*.21,z)+.13+t*.035,z),Vector3(.035,.89+t*.065,.036),Color("#8c8559")) # .3 m of it in the ground

## Only with --gfx-disable=water.
func _old_water() -> ShaderMaterial:
    var shader := Shader.new()
    shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void fragment() {
 float a = sin(UV.x*185.0 + UV.y*23.0 + TIME*2.9);
 float b = sin(UV.x*121.0 - UV.y*45.0 - TIME*2.2);
 float shine = smoothstep(0.56,0.92,a*0.46+b*0.47);
 ALBEDO=mix(vec3(0.12,0.33,0.38),vec3(0.36,0.58,0.60),shine);
 ALPHA=0.55+shine*0.13;
}"""
    var mat:=ShaderMaterial.new()
    mat.shader=shader
    return mat

func _quarry() -> void:
    _sign(-339.5,525.0,"ГЛИНИСТЫЙ ПОДЪЁМ • 4L",PI,Color("#a36f4a"),3.65)
    _sign(-350.4,570.0,"ГРАВИЙ • КАМНИ",PI,Color("#80786f"),3.15)
    _sign(-442,389,"БЕЛЫЙ КАРЬЕР",0.0,Color("#866753"),3.0)
    _sign(-455,423,"СЕРПАНТИН  →",1.0,AMBER,3.0)
    _sign(-395,439,"СМОТРОВАЯ  ↑",0.0,AMBER,2.9)
    for i in 43:
        var a := float(i)*TAU/43.0
        var r := 79.0 + 5.9*sin(i*1.33)
        var x := -418.0+r*cos(a)
        var z := 430.0+r*sin(a)
        if Layout.route_distance(Vector2(x,z))<10.0: continue
        var n := 1.8+2.55*(.5+.5*sin(i*.74))
        terrain._put("stone",_pos(x,z,.1),Vector3(n*1.43,n*.86,n),Color("#a79d8f"),a)
        if i%3==0:
            _block(_pos(x,z,n*.26),Vector3(n*1.02,n*.52,n*.77),a)
        _mark()
    for i in 8:
        var x := -447.0+5.15*i
        var y := 449.0+6.6*cos(i*.43)
        if Layout.route_distance(Vector2(x,y))<10.0: continue
        for j in 3:
            terrain._put("stone",_pos(x+j*.72,y,0.1),Vector3(1.2+i*.17,.7+i*.16,1.4+j*.22),Color("#a39b8e"),(i+j)*.58)
    terrain._lookout(-401,501)
    _sign(-400,498,"ВИД НА КАРЬЕР",0.0,WOOD,3.25)
    for i in 8:
        var x := -411.0+i*2.75
        _box(_pos(x,496,.35),Vector3(.12,1.10,.12),WOOD)
        _box(_pos(x+1.38,496,.80),Vector3(2.76,.10,.10),WOOD)

func _station() -> void:
    for i in 55:
        var x := 167.0+float(i)*2.87
        var p := _pos(x,TRACK_Z)
        for z: float in [-RAIL_Z,RAIL_Z]:
            _box(p+Vector3(0,.110,z),Vector3(2.93,.105,.087),STEEL)
        _box(p+Vector3(0,.041,0),Vector3(.26,.11,2.70),WOOD)
    _box(_pos(247,632,.33),Vector3(54.0,.66,3.75),Color("#9f998d"))
    _block(_pos(247,632,.33),Vector3(54.0,.66,3.75))
    _sign(251,629,"СТАНЦИЯ ТИХАЯ",0.0,Color("#746d86"),3.8)
    _house(231,625,9.2,6.2,0.0,1)
    _house(213,625,7.1,5.5,0.0,3)
    _garage(284,627)
    for i in 3:
        _wagon(_pos(220.0+float(i)*12.8,TRACK_Z),RED if i%2==0 else MOSS)
        _mark()
    _engine(_pos(252.0-SteamEngine.COUPLERS.y,TRACK_Z,SteamEngine.RAIL_TOP)) # the tender holds the last wagon at 252
    _mark()
    # Keep the southern stack; move the row beside the taxi bay behind the
    # warehouse end. Visual crates and colliders use the same coordinates.
    for i in 4:
        var h := .77+.12*i
        for slot: Vector2 in [Vector2(256.0+float(i)*4.7,616.0),Vector2(295.8+float(i)*4.7,628.0)]:
            _box(_pos(slot.x,slot.y,h*.5),Vector3(2.6,h,1.40),WOOD)
            _box(_pos(slot.x,slot.y,h+.10),Vector3(2.66,.25,1.45),WOOD.lightened(.11))
            _block(_pos(slot.x,slot.y,h*.43),Vector3(2.65,h,1.43))
            _mark()
    for x: float in [216,232,248,264,280]:
        _lamp(x,629)

func _wagon(at: Vector3, shell: Color) -> void:
    _box(at+Vector3.UP*2.60,Vector3(11.9,2.50,2.78),shell)
    _box(at+Vector3.UP*1.22,Vector3(12.1,.29,2.50),DARK)
    _box(at+Vector3.UP*3.95,Vector3(12.03,.22,2.91),STEEL)
    _block(at+Vector3.UP*2.03,Vector3(11.85,4.06,2.76))
    for side: float in [-1,1]:
        for j in 9:
            _box(at+Vector3(-5.65+float(j)*1.37,2.60,side*1.408),Vector3(.078,2.37,.050),shell.darkened(.24))
        # The couplers reach half-way to the next wagon.
        _box(at+Vector3(side*6.20,1.22,0),Vector3(.44,.24,.28),DARK)
        for axle: float in [-4.525,-2.675,2.675,4.525]:
            _wheel(at+Vector3(axle,SteamEngine.RAIL_TOP+.475,side*.79))
        for bogie: float in [-3.6,3.6]:
            _box(at+Vector3(bogie,.72,side*.94),Vector3(2.45,.30,.14),DARK)
    for axle: float in [-4.525,-2.675,2.675,4.525]:
        _box(at+Vector3(axle,SteamEngine.RAIL_TOP+.475,0),Vector3(.15,.15,1.78),DARK) # through the wheels into the frames of the bogies

## A wheel of ten sides out of five crossed slabs: it joins the batch of the boxes and costs no draw call. Every slab
## counts here, each shadow pass draws it again.
func _wheel(at: Vector3) -> void:
    const D := .95
    for i in 5:
        terrain._put("box",at,Vector3(.13,D,D*tan(PI/10.0)),STEEL.darkened(.25),PI/2.0,float(i)*PI/5.0)

func _engine(at: Vector3) -> void:
    var engine := SteamEngine.new()
    engine.position = at
    add_child(engine)
    for box: AABB in SteamEngine.HULL:
        _block(at+box.get_center(),box.size)
    var nozzle := Marker3D.new()
    nozzle.name = "RailChimneyNozzle"
    nozzle.position = at+SteamEngine.CHIMNEY
    add_child(nozzle)
    _start_rail_smoke(nozzle)

func _rail_smoke_sprite() -> Texture2D:
    var im := Image.create_empty(64,64,false,Image.FORMAT_RGBA8)
    var noise := FastNoiseLite.new()
    noise.seed = 7021
    noise.frequency = .115
    for y in 64:
        for x in 64:
            var r := Vector2(x-31.5,y-31.5).length()/31.5
            var cloud := noise.get_noise_2d(x,y)
            var opacity := 1.0-smoothstep(.15,.93,r+cloud*.20)
            var shade := .82+cloud*.13
            im.set_pixel(x,y,Color(shade,shade,shade+.025,opacity*.84))
    return ImageTexture.create_from_image(im)

func _start_rail_smoke(nozzle: Marker3D) -> void:
    var sprite := StandardMaterial3D.new()
    sprite.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    sprite.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    sprite.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
    sprite.billboard_keep_scale = true
    sprite.vertex_color_use_as_albedo = true
    sprite.albedo_texture = _rail_smoke_sprite()
    var quad := QuadMesh.new()
    quad.size = Vector2(1.0,1.0)
    quad.material = sprite
    var scale_curve := Curve.new()
    scale_curve.max_value = 5.0
    scale_curve.add_point(Vector2(0.0,.48))
    scale_curve.add_point(Vector2(.24,1.43))
    scale_curve.add_point(Vector2(.64,3.55))
    scale_curve.add_point(Vector2(1.0,4.7))
    var fades := Gradient.new()
    fades.offsets = PackedFloat32Array([0.0,.13,.45,.82,1.0])
    fades.colors = PackedColorArray([
        Color(.28,.29,.31,.94),Color(.35,.36,.38,.84),
        Color(.48,.49,.51,.51),Color(.55,.56,.58,.15),Color(.59,.60,.63,0.0)])
    var smoke := CPUParticles3D.new()
    smoke.name = "RailChimneySmoke"
    smoke.mesh = quad
    smoke.amount = 94
    smoke.lifetime = 7.8
    smoke.lifetime_randomness = .19
    smoke.preprocess = 7.8
    smoke.fixed_fps = 30
    smoke.randomness = .42
    smoke.direction = Vector3(.20,.97,-.12).normalized()
    smoke.spread = 12.0
    smoke.initial_velocity_min = .87
    smoke.initial_velocity_max = 1.43
    smoke.gravity = Vector3(.28,.20,-.085)
    smoke.angular_velocity_min = -19.0
    smoke.angular_velocity_max = 19.0
    smoke.angle_min = -137.0
    smoke.angle_max = 141.0
    smoke.scale_amount_min = .70
    smoke.scale_amount_max = 1.25
    smoke.scale_amount_curve = scale_curve
    smoke.color_ramp = fades
    smoke.draw_order = CPUParticles3D.DRAW_ORDER_VIEW_DEPTH
    smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    nozzle.add_child(smoke)
