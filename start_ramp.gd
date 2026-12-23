extends Node3D
## Builds the start ramp: two concrete track beams with a slot between them, on block piers.
## Wheels read it as "Road" from the body group. One mesh, colours in the vertices.
const Site = preload("res://start_ramp_layout.gd")
const SLAB := 0.24          # slab thickness
const SEAM := 0.025         # visible joint between slabs; the collision has no joints
const CONCRETE := Color("#a6a294")
const WORN := Color("#7b7770")
const RUST := Color("#74402e")
var deck_y := 0.0
var spawn := Vector3.ZERO   # middle of the deck top
var _terrain: Node3D
var _st := SurfaceTool.new()
var _rng := RandomNumberGenerator.new()
var _z: Array[float] = []   # back foot, deck start, deck end, front foot
var _y: Array[float] = []   # top height at those four

func build(course: Node3D) -> void:
    _terrain = course
    _rng.seed = 3601
    var c := Site.CENTER
    deck_y = course.sample(c.x,c.y)+Site.RISE
    spawn = Vector3(c.x,deck_y,c.y)
    _z = [c.y-Site.HALF_LENGTH,c.y-Site.DECK*0.5,c.y+Site.DECK*0.5,c.y+Site.HALF_LENGTH]
    _y = [_foot(_z[0]),deck_y,deck_y,_foot(_z[3])]
    _st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var deck := StaticBody3D.new()
    deck.name = "Deck"
    deck.add_to_group("Road")
    add_child(deck)
    var piers := StaticBody3D.new()
    piers.name = "Piers"
    piers.add_to_group("SceneryCollision")
    add_child(piers)
    var mid := (_z[0]+_z[1])*0.5
    var far_mid := (_z[2]+_z[3])*0.5
    # The collision spans the slot between the beams as well. The inner rails stand there: a wheel
    # that strays inward must not drop a metre, and the flight landing check must see level ground.
    for i in 3:
        _solid(deck,c.x-Site.HALF_WIDTH,c.x+Site.HALF_WIDTH,_z[i],_z[i+1])
    for side: float in [-1.0,1.0]:
        var x0 := c.x+side*Site.GAP*0.5
        var x1 := c.x+side*(Site.GAP*0.5+Site.BEAM)
        for part: Array in [[_z[0],mid],[mid,_z[1]],[_z[1],c.y],[c.y,_z[2]],[_z[2],far_mid],[far_mid,_z[3]]]:
            _slab(x0,x1,part[0]+SEAM*0.5,part[1]-SEAM*0.5)
        _rail(x0,side,_z[0]+1.3,_z[1])
        _rail(x0,side,_z[1],_z[2])
        _rail(x0,side,_z[2],_z[3]-1.3)
        for z: float in [mid,_z[1],c.y,_z[2],far_mid]:
            _pier(piers,(x0+x1)*0.5,z)
    var mesh := _st.commit()
    var material := StandardMaterial3D.new()
    material.vertex_color_use_as_albedo = true
    material.roughness = 0.94
    mesh.surface_set_material(0,material)
    var concrete := MeshInstance3D.new()
    concrete.name = "Concrete"
    concrete.mesh = mesh
    add_child(concrete)

## The end of an incline lies on the lower of the two wheel lines, a little in the soil.
func _foot(z: float) -> float:
    var x := Site.CENTER.x
    return minf(_terrain.sample(x-0.75,z),_terrain.sample(x+0.75,z))-0.05

func top_at(z: float) -> float:
    for i in 3:
        if z <= _z[i+1]:
            return lerpf(_y[i],_y[i+1],clampf((z-_z[i])/(_z[i+1]-_z[i]),0.0,1.0))
    return _y[3]

func _tone(base: Color,spread: float) -> Color:
    return base.lightened(_rng.randf()*spread) if _rng.randf()<0.5 else base.darkened(_rng.randf()*spread)

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,out: Vector3,tint: Color) -> void:
    var normal := (b-a).cross(d-a).normalized()
    if normal.dot(out) < 0.0:
        normal = -normal
    _st.set_color(tint)
    _st.set_normal(normal)
    for tri: Array in [[a,b,c],[a,c,d]]:
        # Godot draws the face whose corners go clockwise.
        var flip: bool = (tri[1]-tri[0]).cross(tri[2]-tri[0]).dot(normal) > 0.0
        for p: Vector3 in ([tri[0],tri[2],tri[1]] if flip else tri):
            _st.add_vertex(p)

func _corners(x0: float,x1: float,z0: float,z1: float,lift := 0.0) -> Array[Vector3]:
    return [Vector3(x0,top_at(z0)+lift,z0),Vector3(x1,top_at(z0)+lift,z0),Vector3(x1,top_at(z1)+lift,z1),Vector3(x0,top_at(z1)+lift,z1)]

## A piece with the top along the ramp profile and vertical sides, `drop` thick.
func _prism(x0: float,x1: float,z0: float,z1: float,lift: float,drop: float,top: Color,side: Color) -> void:
    var t := _corners(x0,x1,z0,z1,lift)
    var b: Array[Vector3] = []
    for p in t:
        b.append(p+Vector3.DOWN*drop)
    _quad(t[0],t[1],t[2],t[3],Vector3.UP,top)
    _quad(b[0],b[1],b[2],b[3],Vector3.DOWN,side.darkened(0.45))
    _quad(t[0],t[1],b[1],b[0],Vector3.FORWARD,side.darkened(0.12))
    _quad(t[3],t[2],b[2],b[3],Vector3.BACK,side.darkened(0.12))
    _quad(t[0],t[3],b[3],b[0],Vector3.LEFT if x0<x1 else Vector3.RIGHT,side)
    _quad(t[1],t[2],b[2],b[1],Vector3.RIGHT if x0<x1 else Vector3.LEFT,side)

## One precast slab: whitewashed sides, a top worn dark where the wheels run.
func _slab(x0: float,x1: float,z0: float,z1: float) -> void:
    var side := _tone(CONCRETE,0.10)
    var lane := (x1-x0)*0.24
    _prism(x0,x1,z0,z1,0.0,SLAB,side.darkened(0.10),side)
    _prism(x0+lane,x1-lane,z0,z1,0.004,0.004,_tone(WORN,0.06),side)

## Rusty guide rail on the inner edge of a beam. Only drawn: a wheel does not feel it.
func _rail(x: float,side: float,z0: float,z1: float) -> void:
    _prism(x,x+side*0.07,z0,z1,0.055,0.055,_tone(RUST,0.10),RUST.darkened(0.18))

func _solid(body: StaticBody3D,x0: float,x1: float,z0: float,z1: float) -> void:
    var points := PackedVector3Array(_corners(x0,x1,z0,z1))
    for i in 4:
        points.append(points[i]+Vector3.DOWN*SLAB)
    var hull := ConvexPolygonShape3D.new()
    hull.points = points
    var shape := CollisionShape3D.new()
    shape.shape = hull
    body.add_child(shape)

## Foundation blocks stacked from the ground up to the slab.
func _pier(body: StaticBody3D,x: float,z: float) -> void:
    var width := 0.86
    var length := 0.56
    var top: float = minf(top_at(z-length*0.5),top_at(z+length*0.5))-SLAB
    var base: float = _terrain.sample(x,z)
    for dx: float in [-0.5,0.5]:
        for dz: float in [-0.5,0.5]:
            base = minf(base,_terrain.sample(x+dx*width,z+dz*length))
    base -= 0.18
    var height: float = top-base
    var rows := maxi(1,roundi(height/0.42))
    for i in rows:
        var inset := 0.0 if i%2==0 else 0.025
        var y0: float = base+height*float(i)/rows
        var y1: float = base+height*float(i+1)/rows-(0.012 if i<rows-1 else 0.0)
        _block(Vector3(x,(y0+y1)*0.5,z),Vector3(width-inset*2.0,y1-y0,length-inset*2.0),_tone(CONCRETE.darkened(0.06),0.08))
    var box := BoxShape3D.new()
    box.size = Vector3(width,height,length)
    var shape := CollisionShape3D.new()
    shape.shape = box
    shape.position = Vector3(x,base+height*0.5,z)
    body.add_child(shape)

func _block(p: Vector3,size: Vector3,tint: Color) -> void:
    var h := size*0.5
    var t: Array[Vector3] = [p+Vector3(-h.x,h.y,-h.z),p+Vector3(h.x,h.y,-h.z),p+Vector3(h.x,h.y,h.z),p+Vector3(-h.x,h.y,h.z)]
    var b: Array[Vector3] = []
    for corner in t:
        b.append(corner+Vector3.DOWN*size.y)
    _quad(t[0],t[1],t[2],t[3],Vector3.UP,tint)
    _quad(t[0],t[1],b[1],b[0],Vector3.FORWARD,tint.darkened(0.12))
    _quad(t[3],t[2],b[2],b[3],Vector3.BACK,tint.darkened(0.12))
    _quad(t[0],t[3],b[3],b[0],Vector3.LEFT,tint)
    _quad(t[1],t[2],b[2],b[1],Vector3.RIGHT,tint)
