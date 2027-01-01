extends RefCounted
## Model-space +Z points toward the hitch. Running gear is owned by TrailerSystem.
const HITCH := [2.4,3.0,3.2,3.65]
const SPORTS_CAR_SCENE := preload("res://art/sports_car.glb")
const STEEL := Color("#65747a")
const BLACK := Color("#222a2e")
const RUBBER := Color("#2d3132")
const METAL := Color("#a1acad")
const DECK := Color("#705746")
const LAMP := Color("#ca3527")
const SILVER := Color("#dce7e7")

class Model:
	var batches := {}

	func put(piece: Mesh, p: Vector3, c: Color, basis := Basis.IDENTITY) -> void:
		if not batches.has(c):
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			batches[c] = surface
		batches[c].append_from(piece,0,Transform3D(basis,p))

	func box(p: Vector3,s: Vector3,c: Color,yaw := 0.0) -> void:
		var b := BoxMesh.new()
		b.size = s
		put(b,p,c,Basis(Vector3.UP,yaw))

	func cyl(p: Vector3,r: float,d: float,c: Color,axis := Vector3.UP,segments := 12) -> void:
		var b := CylinderMesh.new()
		b.top_radius = r
		b.bottom_radius = r
		b.height = d
		b.radial_segments = segments
		b.rings = 0
		put(b,p,c,Basis(Quaternion(Vector3.UP,axis.normalized())))

	func rod(a: Vector3,b: Vector3,r: float,c: Color) -> void:
		var delta := b-a
		cyl((a+b)*.5,r,delta.length(),c,delta,8)

	func finish(n: Node3D) -> void:
		for c: Color in batches:
			var entry: SurfaceTool = batches[c]
			var mesh := entry.commit()
			var paint := StandardMaterial3D.new()
			paint.albedo_color = c
			paint.roughness = .66
			if c==LAMP or c==Color("#e79a3d"):
				paint.emission_enabled = true
				paint.emission = c
				paint.emission_energy_multiplier = .17
			mesh.surface_set_material(0,paint)
			var part := MeshInstance3D.new()
			part.mesh = mesh
			n.add_child(part)

static func _node(parent: Node3D,title: String) -> Node3D:
	var g := Node3D.new()
	g.name = title
	parent.add_child(g)
	return g

static func build(parent: Node3D,kind: int) -> void:
	assert(kind >= 0 and kind < HITCH.size())
	if kind == 3:
		_car_transporter(parent)
		return
	var group := _node(parent,"TrailerFrame")
	var b := Model.new()
	var hitch: float = HITCH[kind]
	var front := 1.03 if kind==0 else 1.30
	var rear := -1.32 if kind==0 else -1.75
	for side: float in [-1,1]:
		b.box(Vector3(side*.71,-.07,(rear+front)*.5),Vector3(.095,.16,front-rear),STEEL)
		b.rod(Vector3(side*.70,-.06,front-.10),Vector3(0,0,hitch-.16),.052,STEEL)
		var total := 1.06 if kind==0 else 1.82
		var sz := total*.5
		b.box(Vector3(side*.962,.137,0),Vector3(.358,.062,total-.22),STEEL)
		for edge: float in [-1,1]:
			b.rod(Vector3(side*.962,.141,edge*(sz-.13)),Vector3(side*.962,.025,edge*sz),.037,STEEL)
			b.box(Vector3(side*.96,.021,edge*sz),Vector3(.355,.095,.075),STEEL)
		b.box(Vector3(side*.963,.063,-.50),Vector3(.018,.060,.094),Color("#e79a3d"))
	b.box(Vector3(0,-.063,rear),Vector3(1.81,.15,.13),STEEL)
	b.box(Vector3(0,.01,rear-.08),Vector3(.25,.095,.03),SILVER)
	b.box(Vector3(0,-.073,front),Vector3(1.57,.14,.12),STEEL)
	b.box(Vector3(0,.006,hitch-.10),Vector3(.154,.102,.26),METAL)
	b.rod(Vector3(0,.08,hitch-.24),Vector3(0,.135,hitch-.10),.027,BLACK)
	b.rod(Vector3(.19,-.18,hitch-.54),Vector3(.19,.16,hitch-.54),.036,METAL)
	b.cyl(Vector3(.19,-.195,hitch-.54),.085,.054,BLACK,Vector3.RIGHT,10)
	b.rod(Vector3(.19,.168,hitch-.54),Vector3(.30,.168,hitch-.54),.019,BLACK)
	if kind<2:
		var span := 1.51 if kind==0 else 1.71
		for i in 8:
			var tint := DECK if i%2==0 else DECK.lightened(.07)
			b.box(Vector3((i-3.5)*span/8.0,.021,(front+rear)*.5),Vector3(span/8.0-.005,.072,front-rear),tint)
		for side: float in [-1,1]:
			b.box(Vector3(side*(span*.5+.019),.083,(front+rear)*.5),Vector3(.054,.145,front-rear),STEEL)
			for z: float in [-1.10,.88]:
				b.rod(Vector3(side*span*.48,.087,z),Vector3(side*span*.48,.139,z+.078),.019,METAL)
	else:
		for z: float in [-1.45,-.66,.25,.98]:
			b.box(Vector3(0,-.061,z),Vector3(1.52,.11,.095),STEEL)
		for side: float in [-1,1]:
			b.box(Vector3(side*.50,.11,-.14),Vector3(.13,.105,2.52),BLACK)
	b.finish(group)
	match kind:
		0: _motorcycle(_node(parent,"Motorcycle"))
		1: _kart(_node(parent,"Crosskart"))
		2: _boat(_node(parent,"Motorboat"))

static func _motorcycle(n: Node3D) -> void:
	var b := Model.new()
	var enamel := Color("#d54a31")
	for z: float in [-.67,.67]:
		b.cyl(Vector3(0,.367,z),.31,.154,RUBBER,Vector3.RIGHT,24)
		b.cyl(Vector3(0,.367,z),.206,.160,METAL,Vector3.RIGHT,18)
		b.cyl(Vector3(0,.367,z),.145,.168,BLACK,Vector3.RIGHT,16)
		for i in 8:
			var a := i*TAU/8.0
			for side: float in [-1,1]:
				b.rod(Vector3(side*.089,.367,z),Vector3(side*.084,.367+sin(a)*.201,z+cos(a)*.201),.012,METAL)
	b.box(Vector3(0,.63,-.04),Vector3(.35,.34,.45),METAL)
	b.box(Vector3(0,.61,-.04),Vector3(.37,.105,.48),BLACK)
	var fuel := SphereMesh.new()
	fuel.radius=.22
	fuel.height=.34
	fuel.radial_segments=14
	fuel.rings=6
	b.put(fuel,Vector3(0,.98,.11),enamel,Basis.from_scale(Vector3(.90,.73,1.68)))
	b.box(Vector3(0,.946,-.455),Vector3(.31,.094,.42),BLACK)
	b.box(Vector3(0,.875,-.655),Vector3(.26,.061,.41),enamel)
	b.box(Vector3(0,.849,-.88),Vector3(.14,.08,.063),LAMP)
	b.box(Vector3(0,.793,.640),Vector3(.242,.056,.46),enamel)
	b.box(Vector3(0,1.027,.61),Vector3(.21,.19,.09),SILVER)
	for side: float in [-1,1]:
		b.rod(Vector3(side*.103,.37,.67),Vector3(side*.105,1.07,.42),.038,METAL)
		b.rod(Vector3(side*.08,1.068,.43),Vector3(side*.315,1.185,.41),.024,METAL)
		b.rod(Vector3(side*.31,1.185,.41),Vector3(side*.38,1.185,.38),.028,BLACK)
		b.rod(Vector3(side*.12,.43,-.66),Vector3(side*.14,.83,-.17),.043,enamel)
		b.rod(Vector3(side*.14,.83,-.19),Vector3(side*.136,.87,.41),.037,enamel)
		b.rod(Vector3(side*.20,.65,-.08),Vector3(side*.196,.75,-.79),.038,METAL)
		b.rod(Vector3(side*.116,.89,.39),Vector3(side*.64,.112,.93),.017,Color("#dfac54"))
	b.finish(n)

static func _kart(n: Node3D) -> void:
	var b := Model.new()
	var green := Color("#bcce52")
	for side: float in [-1,1]:
		for z: float in [-.89,.84]:
			b.cyl(Vector3(side*.58,.327,z),.267,.237,RUBBER,Vector3.RIGHT,21)
			b.cyl(Vector3(side*.58,.327,z),.285,.168,RUBBER,Vector3.RIGHT,18)
			b.cyl(Vector3(side*.58,.327,z),.148,.244,METAL,Vector3.RIGHT,15)
			b.cyl(Vector3(side*.58,.327,z),.065,.252,BLACK,Vector3.RIGHT,10)
		b.rod(Vector3(side*.45,.42,-1.06),Vector3(side*.44,.34,1.08),.047,BLACK)
		b.rod(Vector3(side*.45,.40,-.98),Vector3(side*.34,1.21,-.37),.038,green)
		b.rod(Vector3(side*.34,1.21,-.37),Vector3(side*.31,1.12,.43),.038,green)
		b.rod(Vector3(side*.31,1.12,.43),Vector3(side*.45,.41,.76),.038,green)
		b.rod(Vector3(side*.44,.55,-.56),Vector3(side*.44,.52,.57),.034,green)
		b.box(Vector3(side*.46,.445,-.05),Vector3(.14,.143,.94),green)
	for t: Vector2 in [Vector2(1.21,-.37),Vector2(1.12,.43),Vector2(.42,.85),Vector2(.4,-1.02)]:
		b.rod(Vector3(-.34,t.x,t.y),Vector3(.34,t.x,t.y),.035,green)
	b.box(Vector3(0,.44,.84),Vector3(.58,.16,.53),green)
	b.box(Vector3(0,.51,.90),Vector3(.34,.10,.41),BLACK)
	b.box(Vector3(0,.44,-.91),Vector3(.62,.27,.39),BLACK)
	b.box(Vector3(0,.48,-.17),Vector3(.43,.11,.38),BLACK)
	b.box(Vector3(0,.67,-.33),Vector3(.39,.39,.115),BLACK)
	b.cyl(Vector3(0,.79,.34),.117,.034,METAL,Vector3(0,.79,.61),12)
	b.box(Vector3(0,.849,-1.02),Vector3(.10,.059,.08),LAMP)
	b.finish(n)

static func _hull_mesh() -> ArrayMesh:
	# Port/starboard chine and gunwale sections, tapering to raised bow.
	var slice := [
		Vector4(-1.72,.71,.30,.82),Vector4(-1.20,.83,.26,.81),
		Vector4(-.44,.883,.20,.81),Vector4(.43,.84,.18,.83),
		Vector4(1.11,.66,.28,.91),Vector4(1.65,.34,.40,1.01),
		Vector4(1.98,.024,.59,1.12)]
	var rings: Array[PackedVector3Array] = []
	for p: Vector4 in slice:
		rings.append(PackedVector3Array([Vector3(-p.y,p.w,p.x),Vector3(-p.y*.84,p.z+.22,p.x),
			Vector3(0,p.z,p.x),Vector3(p.y*.84,p.z+.22,p.x),Vector3(p.y,p.w,p.x)]))
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(rings.size()-1):
		for j in 4:
			for pt: Vector3 in [rings[i][j],rings[i+1][j+1],rings[i][j+1],rings[i][j],rings[i+1][j],rings[i+1][j+1]]:
				surf.add_vertex(pt)
	for i in range(1,4):
		for pt: Vector3 in [rings[0][0],rings[0][i],rings[0][i+1]]:
			surf.add_vertex(pt)
	# Close the two fine edges while keeping a deck and open cockpit.
	surf.generate_normals()
	return surf.commit()

static func _boat(n: Node3D) -> void:
	var b := Model.new()
	var blue := Color("#1e78a0")
	var white := Color("#dfdfd5")
	var cockpit := Color("#454b4d")
	b.put(_hull_mesh(),Vector3.ZERO,blue)
	b.box(Vector3(0,.688,-.50),Vector3(1.40,.11,2.23),cockpit)
	b.box(Vector3(0,.77,-1.68),Vector3(1.42,.12,.17),white)
	for side: float in [-1,1]:
		var positions := [Vector3(side*.71,.821,-1.72), Vector3(side*.83,.811,-1.2),
			Vector3(side*.883,.811,-.44),Vector3(side*.84,.829,.43),
			Vector3(side*.66,.912,1.11),Vector3(side*.34,1.013,1.65),Vector3(side*.024,1.123,1.98)]
		for i in range(positions.size()-1):
			b.rod(positions[i],positions[i+1],.040,white)
		b.box(Vector3(side*.40,.80,-.98),Vector3(.63,.13,.36),white)
		b.box(Vector3(side*.38,.87,-.57),Vector3(.44,.12,.42),white)
		b.box(Vector3(side*.38,1.006,-.761),Vector3(.44,.31,.12),white)
		# Two raked windscreen side supports and jetty grab handles.
		b.rod(Vector3(side*.74,.82,.39),Vector3(side*.64,1.239,.18),.022,METAL)
		b.rod(Vector3(side*.42,1.003,1.35),Vector3(side*.03,1.145,1.925),.018,METAL)
		b.rod(Vector3(side*.72,.82,.40),Vector3(side*.03,1.13,1.95),.024,white)
	b.box(Vector3(0,.869,.79),Vector3(.96,.105,.61),white)
	var nose := SurfaceTool.new()
	nose.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [Vector3(-.7,.845,.42),Vector3(0,1.122,1.975),Vector3(.7,.845,.42),Vector3(.7,.844,.418),Vector3(0,1.121,1.973),Vector3(-.7,.844,.418)]:
		nose.add_vertex(v)
	nose.generate_normals()
	b.put(nose.commit(),Vector3.ZERO,white)
	b.rod(Vector3(-.65,1.24,.18),Vector3(.65,1.24,.18),.023,METAL)
	b.box(Vector3(0,.87,-1.88),Vector3(.42,.48,.36),BLACK)
	b.box(Vector3(0,.47,-1.88),Vector3(.15,.43,.20),BLACK)
	b.box(Vector3(0,.32,-1.965),Vector3(.32,.058,.17),METAL)
	b.rod(Vector3(0,.2,1.81),Vector3(0,.68,1.81),.054,STEEL)
	b.cyl(Vector3(0,.71,1.81),.099,.19,RUBBER,Vector3.RIGHT,12)
	b.finish(n)

static func _car_transporter(parent: Node3D) -> void:
	var b := Model.new()
	var frame := _node(parent,"TrailerFrame")
	const FRONT := 2.15
	const REAR := -2.76
	for side: float in [-1,1]:
		b.box(Vector3(side*.978,-.028,-.305),Vector3(.095,.16,4.91),STEEL)
		b.box(Vector3(side*.73,.032,-.305),Vector3(.46,.058,4.90),METAL)
		for slat: int in 24:
			b.box(Vector3(side*.73,.064,REAR+.125+float(slat)*.203),Vector3(.426,.009,.027),BLACK)
		b.box(Vector3(side*1.126,.165,0),Vector3(.324,.064,1.76),STEEL)
		for z: float in [-.93,.93]:
			b.rod(Vector3(side*1.126,.16,z*.88),Vector3(side*1.126,-.045,z*1.16),.051,STEEL)
		b.rod(Vector3(side*.95,-.036,FRONT),Vector3(0,0,3.54),.056,STEEL)
		b.box(Vector3(side*1.025,.004,1.36),Vector3(.025,.065,.18),Color("#e79a3d"))
		b.box(Vector3(side*.76,-.105,-1.30),Vector3(.295,.10,2.50),STEEL)
		# The chocks and ratchet bands line up with the imported wheel centres.
		for axle: Vector2 in [Vector2(.928,.330),Vector2(-1.431,.350)]:
			var x := side*.786
			for sign_z: float in [-1,1]:
				var z := axle.x+sign_z*(axle.y+.045)
				b.box(Vector3(x,.118,z),Vector3(.32,.102,.11),BLACK)
				b.rod(Vector3(x,.09,z+sign_z*.10),Vector3(x,.38,z-sign_z*.03),.019,Color("#f3b458"))
			var prev := Vector3(x,.38,axle.x+axle.y+.014)
			for i: int in range(1,13):
				var a := PI*float(i)/12.0
				var next := Vector3(x,.38+sin(a)*(axle.y+.02),axle.x+cos(a)*(axle.y+.014))
				b.rod(prev,next,.018,Color("#f3b458"))
				prev = next
	for z: float in [REAR,-1.80,-.93,0.0,1.10,FRONT]:
		b.box(Vector3(0,-.040,z),Vector3(2.03,.12,.115),STEEL)
	b.box(Vector3(0,.01,HITCH[3]-.10),Vector3(.17,.115,.294),METAL)
	b.box(Vector3(0,-.014,REAR-.065),Vector3(.30,.105,.032),SILVER)
	b.rod(Vector3(.19,-.18,3.11),Vector3(.19,.16,3.11),.036,METAL)
	b.cyl(Vector3(.19,-.195,3.11),.085,.054,BLACK,Vector3.RIGHT,10)
	b.rod(Vector3(.19,.168,3.11),Vector3(.30,.168,3.11),.019,BLACK)
	b.finish(frame)
	var payload := _node(parent,"SportsCar")
	var exterior := SPORTS_CAR_SCENE.instantiate() as Node3D
	payload.add_child(exterior)
	for part: MeshInstance3D in exterior.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var coat := part.mesh.surface_get_material(i) as BaseMaterial3D
			if coat!=null and coat.emission_enabled:
				coat.cull_mode = BaseMaterial3D.CULL_BACK # its lamps are closed boxes: the shader of all that glows
	exterior.position = Vector3(0,.069,-.320)
	exterior.scale = Vector3.ONE*.96
