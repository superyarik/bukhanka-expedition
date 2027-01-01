extends Node3D
## A concrete vault nested in a separate rocky ridge above the drivable grade.
const L = preload("res://mountain_hangar_layout.gd")
const SEGMENTS := 24
const START_Y := 1.54
const RISE := 5.38
const TUNNEL_BACK := -26.0
const WIDTH := L.CLEAR_HALF_WIDTH

var _mat: Dictionary = {}
var _parts := {}

func build(course: Node3D) -> void:
    transform=L.root_transform()
    _mat["concrete"]=_material(Color("#878477"),true)
    _mat["face"]=_material(Color("#a39b88"),true)
    _mat["ridge"]=_material(Color.WHITE,true)
    _mat["slab"]=_material(Color("#77766d"),false)
    _mat["joint"]=_material(Color("#474941"),false)
    _mat["metal"]=_material(Color("#4b514c"),false)
    _mat["barrier"]=_material(Color("#a58a56"),false)
    _mat["paint"]=_material(Color("#c5bc9b"),false)
    _mat["yellow"]=_material(Color("#d8a044"),false)
    _mat["wood"]=_material(Color("#605345"),false)
    _mat["blue"]=_material(Color("#334c55"),false)
    _mat["lantern"]=_material(Color("#eecb89"),false,Color("#ffe6b4"),1.9)
    _vault("VaultInside",0.0,TUNNEL_BACK,0.0,1.05,1)
    _vault("Mouth",0.68,-0.36,-0.04,1.48,2)
    for z: float in [-3.15,-7.2,-11.3,-15.4,-19.5,-23.6]:
        _vault("Rib",z-0.21,z+0.21,-0.16,0.16,2)
    _mountain(course)
    # Top is zero at the lot; parking and respawn transforms share this datum.
    _box_part("Slab",Vector3(0,-0.075,-11.8),Vector3(14.20,0.15,28.0),"slab",true,true)
    _floor_ramp()
    _box_part("ClosedBack",Vector3(0,3.98,TUNNEL_BACK-0.58),Vector3(16.0,8.05,1.12),"face",true)
    _box_part("RearHorizontalBeam",Vector3(0,3.80,-25.99),Vector3(13.9,0.23,0.24),"concrete")
    for x: float in [-7.41,7.41]:
        _box_part("GatePlinth",Vector3(x,.23,.49),Vector3(.88,.52,1.21),"concrete")
        _box_part("Sills",Vector3(x,.39,-12.95),Vector3(.83,.79,25.9),"concrete")
        _box_part("CableRun",Vector3(signf(x)*6.62,2.24,-12.9),Vector3(.073,.073,25.3),"metal")
        for z: float in [-2.0,-6.0,-10.0,-14.0,-18.0,-22.0,-25.6]:
            _box_part("CableMount",Vector3(signf(x)*6.63,2.24,z),Vector3(.11,.17,.13),"metal")
    for z: float in [-2.6,-7.6,-12.6,-17.6,-22.6]:
        _box_part("FloorExpansion",Vector3(0,0.0015,z),Vector3(13.9,.004,.046),"joint")
    # Two 4.7 m lanes; 13.5 m useful length even with a large 8×8.
    for i: int in range(2):
        var x := float(L.SLOT_LOCAL[i].x)
        for side: float in [-1,1]:
            _box_part("BaySide",Vector3(x+side*2.35,.007,-17.85),Vector3(.09,.009,14.4),"paint")
        _box_part("BayStop",Vector3(x,.008,-24.95),Vector3(4.7,.009,.12),"yellow")
        _label("%02d" % [i+1],Vector3(x,1.92,-25.955),120,.012,Color("#cfd0c4"),0.0)
    _box_part("SlotMedian",Vector3(0,.01,-18.7),Vector3(.10,.012,10.8),"yellow")
    for x: float in [-6.0,6.0]:
        _box_part("ApproachGuide",Vector3(x,.007,.28),Vector3(.09,.01,3.1),"paint")
    for s: float in [-1.0,1.0]:
        _bollard(Vector3(s*7.29,0,1.94))
        for i: int in range(3):
            _box_part("HazardStripe",Vector3(s*7.41,.09+.14*i,1.103),Vector3(.54,.075,.026),"yellow") # on the face of the plinth
    for z: float in [-3.6,-9.6,-15.6,-21.6]:
        for x: float in [-4.25,4.25]:
            _box_part("LampHousing",Vector3(x,5.55,z),Vector3(.34,.18,.98),"metal")
            _box_part("LampLens",Vector3(x,5.446,z),Vector3(.229,.03,.87),"lantern")
        _lamp(Vector3(0,5.22,z),7.3,1.14,Color("#ffe1a0"))
    _lamp(Vector3(0,5.45,.75),8.2,.72,Color("#e9e9d8"))
    # Between the edge of the opening, 6.88 m high, and the outline of the portal over its ends, 7.86 m.
    _box_part("EntrancePlaque",Vector3(0,7.37,.76),Vector3(6.6,.90,.18),"blue")
    _label("ГОРНЫЙ АНГАР",Vector3(0,7.33,.87),112,.0072,Color("#f4efe1"),0.0)
    _box_part("Instructions",Vector3(7.72,1.57,.73),Vector3(1.52,.83,.112),"blue") # on the face of the portal
    _label("U · СМЕНА\nОСТАНОВИСЬ",Vector3(7.72,1.59,.795),53,.0038,Color("#f5eede"),0.0)
    _restrained_props()
    _wayfinding(course)
    _flush_parts()

func _material(color: Color, vertex: bool, em := Color.BLACK, power := 0.0) -> StandardMaterial3D:
    var mat:=StandardMaterial3D.new()
    mat.albedo_color=color
    mat.vertex_color_use_as_albedo=vertex
    mat.roughness=0.93
    if power>0.0:
        mat.emission_enabled=true
        mat.emission=em
        mat.emission_energy_multiplier=power
    return mat

func _box_part(title: String,p: Vector3,dims: Vector3,k: String,solid := false,road := false) -> void:
    if solid:
        var root := StaticBody3D.new()
        root.name=title
        root.position=p
        if road:
            root.add_to_group("Road")
        else:
            root.add_to_group("SceneryCollision")
        var vol:=BoxShape3D.new()
        vol.size=dims
        var shape:=CollisionShape3D.new()
        shape.shape=vol
        root.add_child(shape)
        add_child(root,true)
        var m:=MeshInstance3D.new()
        var b:=BoxMesh.new()
        b.size=dims
        m.mesh=b
        m.material_override=_mat[k]
        root.add_child(m)
    else:
        if not _parts.has(k): _parts[k]=[]
        _parts[k].append(Transform3D(Basis.IDENTITY.scaled(dims),p))

func _flush_parts() -> void:
    var box:=BoxMesh.new()
    for k: String in _parts:
        var multi:=MultiMesh.new()
        multi.transform_format=MultiMesh.TRANSFORM_3D
        multi.mesh=box
        multi.instance_count=_parts[k].size()
        for i: int in multi.instance_count: multi.set_instance_transform(i,_parts[k][i])
        var n:=MultiMeshInstance3D.new()
        n.name="Fixtures_"+k
        n.multimesh=multi
        n.material_override=_mat[k]
        add_child(n)
    _parts.clear()

func _quad(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,n: Vector3,color: Color) -> void:
    # Godot front faces are clockwise. Reorient if necessary; matching mesh and collision.
    var tri: Array[Vector3]=[a,b,c,a,c,d]
    if (c-a).cross(b-a).dot(n)<0.0: tri=[a,c,b,a,d,c]
    for v: Vector3 in tri:
        st.set_normal(n)
        st.set_color(color)
        st.add_vertex(v)

func _profile(z: float,offset: float) -> Array[Vector3]:
    var out: Array[Vector3]=[Vector3(-WIDTH-offset,-.18,z)]
    for i: int in range(SEGMENTS+1):
        var t := PI*float(SEGMENTS-i)/SEGMENTS
        out.append(Vector3(cos(t)*(WIDTH+offset),START_Y+sin(t)*(RISE+offset),z))
    out.append(Vector3(WIDTH+offset,-.18,z))
    return out

func _vault(title: String,za: float,zb: float,inner: float,outer: float,mode: int) -> void:
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var a:=_profile(za,inner)
    var b:=_profile(zb,inner)
    var c:=_profile(za,outer)
    var d:=_profile(zb,outer)
    var hi: float=maxf(za,zb)
    for i: int in range(a.size()-1):
        var j:=i+1
        var n:=Vector3(a[j].y-a[i].y,a[i].x-a[j].x,0).normalized()
        var c0:=Color("#77756d").lerp(Color("#b6ad98"),.44+.17*sin(i*1.6)+.09*cos(i*.6))
        if mode==1:
            # Segmented shuttering joints in the barrel, without closing off the entrance.
            for k: int in range(11):
                var p0:=lerpf(za,zb,float(k)/11)
                var p1:=lerpf(za,zb,float(k+1)/11)
                var tone:=c0.darkened(.11+(0.055 if k%2==0 else .025))
                _quad(st,Vector3(a[i].x,a[i].y,p0),Vector3(a[j].x,a[j].y,p0),Vector3(a[j].x,a[j].y,p1),Vector3(a[i].x,a[i].y,p1),n,tone)
        else:
            _quad(st,a[i],a[j],b[j],b[i],n,c0.lightened(.11))
        _quad(st,c[i],c[j],d[j],d[i],-n,c0.darkened(.10))
        _quad(st,a[i],a[j],c[j],c[i],Vector3(0,0,1 if za==hi else -1),c0.lightened(.18 if mode==2 else .05))
        _quad(st,b[i],b[j],d[j],d[i],Vector3(0,0,1 if zb==hi else -1),c0)
    var mesh:=st.commit()
    _solid_mesh(title,mesh,"face" if mode==2 else "concrete")

func _solid_mesh(title: String,mesh: ArrayMesh,k: String,road := false) -> void:
    var b:=StaticBody3D.new()
    b.name=title
    b.add_to_group("Road" if road else "SceneryCollision")
    add_child(b,true)
    var m:=MeshInstance3D.new()
    m.mesh=mesh
    m.material_override=_mat[k]
    b.add_child(m)
    var coll:=CollisionShape3D.new()
    var shape:=mesh.create_trimesh_shape()
    shape.backface_collision=true
    coll.shape=shape
    b.add_child(coll)

func _floor_ramp() -> void:
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    _quad(st,Vector3(-7.12,-.056,4.0),Vector3(7.12,-.056,4.0),Vector3(7.10,0,2.19),Vector3(-7.10,0,2.19),Vector3.UP,Color.WHITE)
    _solid_mesh("SlabThreshold",st.commit(),"slab",true)

func _mountain(course: Node3D) -> void:
    # Uneven cross-sections over the OUTSIDE of the vault only. Ends follow the actual terrain.
    # Sections begin behind the lintel; no faceted rock is drawn across the driving aperture.
    var depths: Array[float]=[-0.36,-1.80,-3.9,-6.7,-9.5,-12.4,-15.2,-18.0,-20.4,-23.1,-25.6,-28.0,-31.0,-34.0,-38.5,-44.0,-48.0]
    var heights: Array[float]=[8.0,8.75,10.7,12.5,13.7,14.3,15.2,15.7,15.0,14.4,13.8,12.2,10.2,7.4,4.55,1.3,-.25]
    var wings: Array[float]=[9.63,11.1,13.0,15.1,17.1,19.1,20.1,19.9,19.3,18.1,17.0,16.3,16.1,15.7,14.7,11.7,8.8]
    var g: Array[PackedVector3Array]=[]
    const N:=26
    for j: int in depths.size():
        var ring:=PackedVector3Array()
        for i: int in range(N+1):
            var t := PI*float(N-i)/N
            var hump:=sin(t)
            var uneven := sin(float(i)*2.5+float(j)*.83)*.52+cos(float(i)*.67-float(j)*1.12)*.39
            var x:=cos(t)*(wings[j]+(0.13 if j==0 else uneven*.91))
            var p:=L.world_at(Vector3(x,0,depths[j]))
            var base: float=course.sample(p.x,p.z)-L.FLOOR_TOP-0.14
            var y:=base+hump*heights[j]+hump*uneven*(.18 if j==0 else .89)
            if j>=depths.size()-2:
                # The tail runs out into the ground: no noisy fringe poking up as loose slivers.
                y=base+hump*heights[j]*.5-(.35 if j==depths.size()-1 else 0.0)
            if i==0 or i==N:
                y-=.3 # Bury the foot so a falling terrain never shows a gap under the shell.
            if j<12 and absf(x)<8.7:
                # The rock cannot poke through the outer concrete lining.
                var arch_y:=START_Y+(RISE+1.08)*sqrt(maxf(0.0,1.0-pow(x/(WIDTH+1.08),2.0)))
                y=maxf(arch_y+.115,y)
            ring.append(Vector3(x,y,depths[j]))
        g.append(ring)
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for j: int in range(g.size()-1):
        for i: int in range(N):
            var a: Vector3=g[j][i]
            var b: Vector3=g[j][i+1]
            var c: Vector3=g[j+1][i+1]
            var d: Vector3=g[j+1][i]
            var n: Vector3=(c-a).cross(b-a).normalized()
            # Face outward from this section's axis. Flipping by "up" alone turns the steep
            # flanks inside out, and the culled quads open holes through the whole shell.
            # The height of the axis is that of the feet of both rings: behind, the ground falls away between them.
            var axis:=Vector3(0.0,(g[j][0].y+g[j][N].y+g[j+1][0].y+g[j+1][N].y)*.25,(a.z+c.z)*.5)
            if n.dot((a+b+c+d)*.25-axis)<0.0: n=-n
            var band:=.36+.14*sin(i*.75+j*.88)+.13*cos(i*2.13-j*1.37)
            var color:=Color("#59574e").lerp(Color("#9f9982"),band)
            var dirt:=clampf(n.y*.27+(0.2 if j>8 else -.08)+maxf(absf(a.x)-8.0,0.0)*.023,0.0,.62)
            color=color.lerp(Color("#676b4b"),dirt)
            _quad(st,a,b,c,d,n,color)
    # Infill the cliff face between rock and concrete, strictly above the portal's outer outline.
    for i: int in range(N):
        var a: Vector3=g[0][i]
        var b: Vector3=g[0][i+1]
        var c:=_portal_edge(b)
        var d:=_portal_edge(a)
        _quad(st,a,b,c,d,Vector3.BACK,Color("#787361").darkened(.10+.11*sin(i*1.3)))
    _solid_mesh("RockOverburden",st.commit(),"ridge")

## Where the infill meets the portal: behind its outline. Beside the gate it goes down as far as the rock does.
func _portal_edge(rock: Vector3) -> Vector3:
    if absf(rock.x)<8.25: return Vector3(rock.x,_rim_y(rock.x,1.25),-.355)
    return Vector3(signf(rock.x)*8.25,minf(rock.y,START_Y),-.355)

func _rim_y(x: float, offset: float) -> float:
    return START_Y+(RISE+offset)*sqrt(maxf(0.0,1.0-pow(x/(WIDTH+offset),2.0)))

func _bollard(p: Vector3) -> void:
    _box_part("Bollard",p+Vector3.UP*.59,Vector3(.28,1.18,.28),"metal",true)
    _box_part("BollardTop",p+Vector3.UP*1.18,Vector3(.29,.12,.29),"yellow")
    for y: float in [.29,.61,.96]:
        _box_part("BollardBand",p+Vector3.UP*y,Vector3(.292,.13,.292),"yellow")

func _restrained_props() -> void:
    # Low-profile shelves are outside the marked slots and the paved entry aisle.
    for s: float in [-1.0,1.0]:
        _box_part("RearLocker",Vector3(s*6.37,1.05,-24.95),Vector3(.66,2.1,1.12),"metal",true)
        _box_part("LockerInset",Vector3(s*6.37,1.15,-24.37),Vector3(.53,1.76,.04),"slab")
        _box_part("LockerHandle",Vector3(s*6.28,1.0,-24.328),Vector3(.071,.23,.068),"metal")
    _box_part("Bench",Vector3(0,.56,-25.56),Vector3(2.1,.15,.61),"wood",true)
    _box_part("BenchFrame",Vector3(0,.23,-25.55),Vector3(1.97,.41,.42),"metal")
    for x: float in [-.67,.67]:
        _box_part("BenchTray",Vector3(x,.70,-25.56),Vector3(.43,.11,.33),"joint")

func _lamp(p: Vector3,r: float,e: float,c: Color) -> void:
    var a:=OmniLight3D.new()
    a.position=p
    a.light_color=c
    a.light_energy=e
    a.omni_range=r
    a.omni_attenuation=1.08
    a.shadow_enabled=false
    add_child(a)

func _label(text: String,p: Vector3,size: int,pixel: float,c: Color,yaw: float) -> void:
    var l:=Label3D.new()
    l.text=text
    l.position=p
    l.rotation.y=yaw
    l.font_size=size
    l.pixel_size=pixel
    l.outline_size=4
    l.modulate=c
    l.no_depth_test=false
    add_child(l)

func _wayfinding(course: Node3D) -> void:
    var tr:=transform.affine_inverse()
    var wp:=Vector3(435.5,course.sample(435.5,350.0),350.0)
    var p: Vector3=tr*wp
    _box_part("RoadsidePost",p+Vector3.UP*.92,Vector3(.14,1.84,.14),"metal")
    _box_part("RoadsideSign",p+Vector3.UP*1.85,Vector3(.18,.67,2.73),"blue")
    _label("ГОРНЫЙ АНГАР →",p+Vector3(.105,1.87,0),64,.0044,Color("#faf1d7"),PI/2.0)
