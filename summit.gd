extends Node3D
## The big rock over the mountain hangar with the road to its top: what stands in the world of the baked shape
## (summit_layout.gd). The ground material, the snow and the tracks come by the meta of the bodies, as for the land.
const L = preload("res://summit_layout.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const WHITE := Color("#e9e5d8")
const RED := Color("#a8392c")
const BLACK := Color("#26282a")
const POST := Color("#6a6c66")
const BLUE := Color("#334c55")
const DEEP := 1.2 # metres of a post under the ground: at the edge of the road it falls away, and on the grass its triangles lie low
## «15» of flat pieces, 0.28 m high.
const FIFTEEN: Array[PackedVector2Array] = [
    [Vector2(-.115,-.14),Vector2(-.065,-.14),Vector2(-.065,.14),Vector2(-.105,.14),Vector2(-.175,.085),Vector2(-.155,.05),Vector2(-.115,.075)],
    [Vector2(.005,.095),Vector2(.165,.095),Vector2(.165,.14),Vector2(-.04,.14),Vector2(-.04,-.01),Vector2(.005,.01)],
    [Vector2(-.04,-.01),Vector2(.005,.01),Vector2(.07,.045),Vector2(.14,.02),Vector2(.17,-.045),Vector2(.125,-.035),Vector2(.105,-.01),Vector2(.07,.003),Vector2(.0,-.02)],
    [Vector2(.17,-.045),Vector2(.14,-.115),Vector2(.07,-.14),Vector2(-.04,-.125),Vector2(-.03,-.085),Vector2(.07,-.095),Vector2(.11,-.075),Vector2(.125,-.035)]]

const FAR := preload("res://summit_far.gdshader")

var _st: SurfaceTool
var _far: ShaderMaterial
var _behind: Array[MeshInstance3D] = [] # the chunks that the wall over the gate covers

func build(course: Node3D) -> void:
    var ground := _body(course,"SummitRoad",L.ROCK.faces.slice(0,L.ROCK.road_corners),["Dirt"])
    ground.set_meta("winter_ground",true)
    _body(course,"SummitRock",L.ROCK.faces.slice(L.ROCK.road_corners)+L.ROCK.loose_faces,["SceneryCollision","Rock"])
    for arrays: Array in L.ROCK.chunks:
        var mesh := ArrayMesh.new()
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
        mesh.surface_set_material(0,course.ground_material())
        var part := MeshInstance3D.new()
        part.mesh = mesh
        part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        ground.add_child(part)
        if ground.get_child_count()>2: _behind.append(part) # after the collider and the first chunk
    var plain := StandardMaterial3D.new() # a shadow has no colour, but the warm-up asks each mesh what it wears
    for arrays: Array in L.ROCK.shades:
        var mesh := ArrayMesh.new()
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
        var shade := MeshInstance3D.new()
        shade.mesh = mesh
        shade.material_override = plain
        shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
        add_child(shade)
    _far_body()
    _signs(course)

## Before the gate and in the hall one sees the first chunk only. This runs after lab.gd has moved the camera.
func _process(_dt: float) -> void:
    var camera := get_viewport().get_camera_3d()
    var whole := camera==null or not L.before_gate(camera.global_position)
    if _behind[0].visible!=whole:
        for part in _behind: part.visible = whole

## What one sees of the rock behind the view distance. It is drawn before all else that is not solid, and wherever the
## camera looks: the box of a mesh behind the far plane would never be in the picture. So the start view has it too, and
## the warm-up needs no sample of its shader.
func _far_body() -> void:
    _far = ShaderMaterial.new()
    _far.shader = FAR
    _far.render_priority = Material.RENDER_PRIORITY_MIN
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,L.ROCK.far_body)
    mesh.surface_set_material(0,_far)
    var body := MeshInstance3D.new()
    body.name = "FarBody"
    body.mesh = mesh
    body.position = L.FAR_MIDDLE
    body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    body.custom_aabb = AABB(Vector3.ONE*-2000.0,Vector3.ONE*4000.0)
    add_child(body)

## The light and the haze of the scene for the far body, which takes none itself: after each change of it (day_night.gd).
func set_light(env: Environment,sun: DirectionalLight3D) -> void:
    var ambient := env.ambient_light_color.srgb_to_linear()*env.ambient_light_energy
    var beam := sun.light_color.srgb_to_linear()*sun.light_energy
    _far.set_shader_parameter("ambient",Vector3(ambient.r,ambient.g,ambient.b))
    _far.set_shader_parameter("sun_light",Vector3(beam.r,beam.g,beam.b))
    _far.set_shader_parameter("sun_way",sun.global_basis.z)
    var haze := env.fog_light_color.srgb_to_linear()*env.fog_light_energy
    _far.set_shader_parameter("haze",Vector3(haze.r,haze.g,haze.b))
    _far.set_shader_parameter("haze_density",env.fog_density if env.fog_enabled else 0.0)

func set_snow(cover: float) -> void:
    _far.set_shader_parameter("snow_cover",cover)

## A child of the course itself: there the winter and the ground material look for the ground.
func _body(course: Node3D,title: String,faces: PackedVector3Array,groups: Array) -> StaticBody3D:
    var body := StaticBody3D.new()
    body.name = title
    for group: String in groups: body.add_to_group(group)
    course.add_child(body)
    var shape := ConcavePolygonShape3D.new()
    shape.backface_collision = true
    shape.set_faces(faces)
    var hull := CollisionShape3D.new()
    hull.shape = shape
    body.add_child(hull)
    return body

# ---------------------------------------------------------------------------- the signs

## All of them in one mesh without a texture: in the line of the edge stones, so that the road keeps its width.
func _signs(course: Node3D) -> void:
    _st = SurfaceTool.new()
    _st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for turn: Dictionary in L.turns():
        _warning(course,turn.first-13,1,turn.side)
        _warning(course,turn.last+13,-1,-turn.side)
        for part: float in [0.3,0.5,0.7]: _chevron(course,roundi(lerpf(turn.first,turn.last,part)),turn.side)
    _fork(course)
    _top(course)
    var mat := StandardMaterial3D.new()
    mat.vertex_color_use_as_albedo = true
    mat.roughness = 0.75
    var all := MeshInstance3D.new()
    all.name = "SummitSigns"
    all.mesh = _st.commit()
    all.material_override = mat
    if MobileQuality.wanted(): # the signs of the whole road are one mesh: a phone would draw all of them into the shadow
        all.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(all)
    _st = null

## A flat piece from the corners `points` (to the right, up), which faces +Z of `at`, `lift` before it.
func _flat(at: Transform3D,points: PackedVector2Array,color: Color,lift := 0.0) -> void:
    var corners := Geometry2D.triangulate_polygon(points)
    for t in range(0,corners.size(),3):
        var three: Array[Vector2] = [points[corners[t]],points[corners[t+1]],points[corners[t+2]]]
        if (three[1]-three[0]).cross(three[2]-three[0])>0.0: three.reverse() # front faces are clockwise
        for p in three:
            _st.set_normal(at.basis.z.normalized())
            _st.set_color(color)
            _st.add_vertex(at*Vector3(p.x,p.y,lift))

func _box(at: Transform3D,size: Vector3,color: Color) -> void:
    for turn: Basis in [Basis.IDENTITY,Basis(Vector3.UP,PI/2),Basis(Vector3.UP,PI),Basis(Vector3.UP,-PI/2),Basis(Vector3.RIGHT,-PI/2)]:
        var side := (turn.inverse()*size).abs()*0.5
        _flat(at*Transform3D(turn,turn.z*side.z),PackedVector2Array([Vector2(-side.x,-side.y),Vector2(side.x,-side.y),Vector2(side.x,side.y),Vector2(-side.x,side.y)]),color)

## The foot of a sign beside metre `i` and what it faces. `side` 1: to the right of the way up.
func _beside(course: Node3D,i: int,side: float,off: float,facing: Vector2) -> Transform3D:
    var p := L.beside(i,side*(L.ROCK.half[i]+off))
    return Transform3D(Basis(Vector3.UP,atan2(facing.x,facing.y)),Vector3(p.x,maxf(course.sample(p.x,p.y),L.ROCK.road[i].y-0.3),p.y))

## A red triangle with a bent arrow, for those who drive in the direction `way` (1: up) into a turn to the side `bend`.
func _warning(course: Node3D,i: int,way: int,bend: float) -> void:
    var ahead := L.heading(i)*way
    # On the outer side of the turn: that is where one looks, and there is the edge.
    var at := _beside(course,i,-bend*way,0.12,-ahead)
    _box(at*Transform3D(Basis.IDENTITY,Vector3(0,1.15-DEEP*.5,-.05)),Vector3(.09,2.3+DEEP,.09),POST)
    var middle := at*Transform3D(Basis.IDENTITY,Vector3(0,2.45,0))
    _flat(middle,PackedVector2Array([Vector2(-.62,-.46),Vector2(.62,-.46),Vector2(0,.62)]),RED)
    _flat(middle,PackedVector2Array([Vector2(-.46,-.37),Vector2(.46,-.37),Vector2(0,.43)]),WHITE,.012)
    _flat(middle*Transform3D(Basis(Vector3.UP,PI),Vector3(0,0,-.004)),PackedVector2Array([Vector2(-.62,-.46),Vector2(.62,-.46),Vector2(0,.62)]),POST)
    # The arrow goes up and comes back on the side of the turn.
    var arrow: Array[PackedVector2Array] = [PackedVector2Array([Vector2(-.11,-.30),Vector2(-.04,-.30),Vector2(-.04,0),Vector2(-.11,0)]),
        PackedVector2Array([Vector2(-.11,0),Vector2(.11,0),Vector2(.11,.07),Vector2(-.11,.07)]),
        PackedVector2Array([Vector2(.04,-.10),Vector2(.11,-.10),Vector2(.11,0),Vector2(.04,0)]),
        PackedVector2Array([Vector2(-.02,-.10),Vector2(.075,-.25),Vector2(.17,-.10)])]
    for piece in arrow:
        if bend<0.0: # to the left
            for k in piece.size(): piece[k].x = -piece[k].x
        _flat(middle,piece,BLACK,.024)
    # Under it the speed for the turn: a heavy car slides out of it when it drives faster.
    var plate := at*Transform3D(Basis.IDENTITY,Vector3(0,1.55,0))
    for ring: Array in [[.37,RED,0.0],[.285,WHITE,.012]]:
        var round_plate := PackedVector2Array()
        for k in 12: round_plate.append(Vector2.from_angle(TAU*k/12.0)*ring[0])
        _flat(plate,round_plate,ring[1],ring[2])
        if ring[1]==RED: _flat(plate*Transform3D(Basis(Vector3.UP,PI),Vector3(0,0,-.004)),round_plate,POST)
    for piece: PackedVector2Array in FIFTEEN: _flat(plate,piece,BLACK,.024)

## A red board with white arrows at the outer edge of a turn.
func _chevron(course: Node3D,i: int,bend: float) -> void:
    var inward := L.heading(i).orthogonal()*-bend
    var at := _beside(course,i,-bend,0.12,inward)
    for x: float in [-.8,.8]: _box(at*Transform3D(Basis.IDENTITY,Vector3(x,.72-DEEP*.5,-.05)),Vector3(.09,1.44+DEEP,.09),POST)
    var board := at*Transform3D(Basis.IDENTITY,Vector3(0,1.6,0))*Transform3D(Basis.from_scale(Vector3(1.45,1.45,1)),Vector3.ZERO)
    var rim := PackedVector2Array([Vector2(-.95,-.3),Vector2(.95,-.3),Vector2(.95,.3),Vector2(-.95,.3)])
    _flat(board,rim,RED)
    _flat(board*Transform3D(Basis(Vector3.UP,PI),Vector3(0,0,-.004)),rim,POST)
    # Seen from the road the way up goes on to the side of the turn.
    for x: float in [-.6,0.0,.6]:
        var s := bend
        _flat(board,PackedVector2Array([Vector2(x-.17*s,-.22),Vector2(x-.01*s,-.22),Vector2(x+.17*s,0),Vector2(x-.01*s,.22),Vector2(x-.17*s,.22),Vector2(x+.01*s,0)]),WHITE,.012)

## A board on two posts that faces `facing`. Gives back the middle of its front.
func _board(course: Node3D,p: Vector2,facing: Vector2,size: Vector2,high: float,words: String,letters: float,aside := 0.0) -> Transform3D:
    var at := Transform3D(Basis(Vector3.UP,atan2(facing.x,facing.y)),Vector3(p.x,course.sample(p.x,p.y),p.y))
    for x: float in [-.36,.36]: _box(at*Transform3D(Basis.IDENTITY,Vector3(x*size.x,(high-DEEP)*.5,-.09)),Vector3(.11,high+DEEP,.11),POST)
    _box(at*Transform3D(Basis.IDENTITY,Vector3(0,high,0)),Vector3(size.x,size.y,.08),BLUE)
    var text := Label3D.new()
    text.text = words
    text.font_size = 64
    text.pixel_size = letters
    text.outline_size = 0 # an outline is a draw call of its own
    text.line_spacing = -8.0
    text.modulate = Color("#f5eede")
    text.transform = at*Transform3D(Basis.IDENTITY,Vector3(aside,high,.05))
    add_child(text)
    return at*Transform3D(Basis.IDENTITY,Vector3(0,high,0))

func _fork(course: Node3D) -> void:
    var at := _board(course,Vector2(450.5,353.5),Vector2(-1,-.35),Vector2(3.5,1.05),1.95,"НА ВЕРШИНУ\n700 м · 12 %",.0062,.32)
    var tip := PackedVector2Array([Vector2(-.05,-.33),Vector2(.05,-.33),Vector2(.05,.08),Vector2(.2,.08),Vector2(0,.34),Vector2(-.2,.08),Vector2(-.05,.08)])
    _flat(at*Transform3D(Basis(Vector3.BACK,-.6),Vector3(-1.35,0,0)),tip,Color("#f5eede"),.053)

func _top(course: Node3D) -> void:
    _board(course,L.SIGN,L.SIGN_FACES,Vector2(3.6,1.5),2.1,"ВЕРШИНА\n%d м" % roundi(L.TOP_Y),.0095)
    # A flag on the cairn beside it.
    var at := Transform3D(Basis(Vector3.UP,.5),Vector3(L.CAIRN.x,course.sample(L.CAIRN.x,L.CAIRN.y),L.CAIRN.y))
    _box(at*Transform3D(Basis.IDENTITY,Vector3(0,2.7,0)),Vector3(.1,6.2,.1),POST)
    for side: float in [0.0,PI]:
        var cloth := at*Transform3D(Basis.IDENTITY,Vector3(0,5.1,0))*Transform3D(Basis(Vector3.UP,side),Vector3.ZERO)
        var s := 1.0 if side==0.0 else -1.0
        _flat(cloth,PackedVector2Array([Vector2(.05*s,-.5),Vector2(1.5*s,-.33),Vector2(1.35*s,.05),Vector2(1.55*s,.42),Vector2(.05*s,.55)]),RED)
