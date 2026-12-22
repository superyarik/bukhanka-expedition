extends Node3D
## Paint and soft visual training cones. Do not claim or block approach lanes.
const Site = preload("res://trailer_layout.gd")
const CREAM := Color("#eee3ba")
const AMBER := Color("#eab15d")
const INK := Color("#303e43")
const STRIPE := Color("#79a99d")
const STEEL := Color("#626966")
const CONE := Color("#d87936")
const SLALOM_X := 277.0
const PARK_W := 5.8
const PARK_NEAR := 348.0
const PARK_FAR := 360.5
var terrain: Node3D
var _items: Dictionary = {}
var _materials: Dictionary = {}
var _meshes: Dictionary = {}

func build(course: Node3D) -> void:
    terrain=course
    name="TrailerTrainingYard"
    var cube:=BoxMesh.new()
    _meshes["box"]=cube
    var cone:=CylinderMesh.new()
    cone.bottom_radius=0.25
    cone.top_radius=0.056
    cone.height=0.58
    cone.radial_segments=9
    cone.rings=1
    _meshes["cone"]=cone
    var band:=CylinderMesh.new()
    band.bottom_radius=0.145
    band.top_radius=0.116
    band.height=.088
    band.radial_segments=9
    band.rings=1
    _meshes["band"]=band
    _main_edges()
    _parking_lot()
    _practice_lanes()
    _gates_and_posts()
    _flush()

func _main_edges() -> void:
    # Broken boundary between the exercises and turnarounds; only the outer edges
    # are restricted visually. The 96 m wide north/south aprons remain maneuverable.
    for x: float in [188.0,292.0]:
        _stripe(Vector2(x,337.0),Vector2(x,423.3),CREAM,.25)
        for z: float in [338.0,348.8,359.4,371.2,383.0,395.0,407.0,419.0]:
            _cone(Vector2(x,z))
    _stripe(Vector2(189,423.1),Vector2(290.8,423.1),CREAM,.25)
    for x: float in [204.0,218.0,232.0,246.0,260.0,274.0,289.0]:
        _cone(Vector2(x,423.1))
    _stripe(Vector2(188,337.1),Vector2(223,337.1),CREAM)
    _stripe(Vector2(250,337.1),Vector2(292,337.1),CREAM)
    _arrow(Vector2(237,343.3),Vector2(0,1),2.6,STRIPE)
    _stripe(Vector2(239.2,362.5),Vector2(289,362.5),CREAM,.17,true)
    _stripe(Vector2(191,366.7),Vector2(237.5,366.7),CREAM,.17,true)

func _parking_lot() -> void:
    for i: int in Site.PARKS.size():
        var p: Vector2=Site.PARKS[i]
        _stripe(Vector2(p.x-PARK_W*.5,PARK_NEAR),Vector2(p.x-PARK_W*.5,PARK_FAR),AMBER,.20)
        _stripe(Vector2(p.x+PARK_W*.5,PARK_NEAR),Vector2(p.x+PARK_W*.5,PARK_FAR),AMBER,.20)
        _stripe(Vector2(p.x-PARK_W*.5,PARK_NEAR),Vector2(p.x+PARK_W*.5,PARK_NEAR),AMBER,.22)
        _stripe(Vector2(p.x-.57,p.y+2.55),Vector2(p.x+.57,p.y+2.55),AMBER,.13)
        _arrow(Vector2(p.x,363.0),Vector2(0,-1),1.85,AMBER)
        _post_sign(Vector2(p.x,347.17),"%02d" % [i+1],Vector2(1.47,.50),26,AMBER,0.0)
    _post_sign(Vector2(192,350),"ПРИЦЕПЫ 01–%02d" % Site.PARKS.size(),Vector2(4.5,.65),47,AMBER,0.0)

func _practice_lanes() -> void:
    # Open, reversible exercise bays: white lines and soft cones are training
    # guides, never hidden static blockers for a reversing vehicle.
    const HALF:=Site.REVERSE_HALF
    const FRONT:=Site.REVERSE_FRONT_Z
    const BACK:=Site.REVERSE_BACK_Z
    for x: float in Site.REVERSE_BAYS_X:
        _stripe(Vector2(x-HALF,FRONT),Vector2(x-HALF,BACK),CREAM,.20)
        _stripe(Vector2(x+HALF,FRONT),Vector2(x+HALF,BACK),CREAM,.20)
        _stripe(Vector2(x-HALF,BACK),Vector2(x+HALF,BACK),CREAM,.28)
        _stripe(Vector2(x-2.7,407.15),Vector2(x+2.7,407.15),AMBER,.20,true)
        _cone(Vector2(x-Site.REVERSE_CONE.x,Site.REVERSE_CONE.y))
        _cone(Vector2(x+Site.REVERSE_CONE.x,Site.REVERSE_CONE.y))
        _arrow(Vector2(x,391.2),Vector2(0,1),2.3,AMBER)
    _post_sign(Vector2(191.4,398.3),"ЗАДНИЙ ХОД",Vector2(4.2,.65),46,AMBER,-PI/2)
    for x: float in [245.0,254.0,263.0]:
        _stripe(Vector2(x,370.3),Vector2(x,406.5),STRIPE,.20,true)
    for x: float in [249.5,258.5]:
        _arrow(Vector2(x,370.5),Vector2(0,1),2.7,STRIPE)
        _arrow(Vector2(x,406.8),Vector2(0,1),2.7,STRIPE)
    _post_sign(Vector2(244.0,366.9),"СКВОЗНОЙ ПРОЕЗД",Vector2(5.35,.65),44,Color("#c6e2d6"),PI)
    _stripe(Vector2(SLALOM_X-7.5,371.8),Vector2(SLALOM_X-7.5,410.9),CREAM,.15,true)
    _stripe(Vector2(SLALOM_X+7.5,371.8),Vector2(SLALOM_X+7.5,410.9),CREAM,.15,true)
    for i: int in range(6):
        _cone(Vector2(SLALOM_X+1.50*(-1 if i%2==0 else 1),374.9+i*6.38))
    _arrow(Vector2(SLALOM_X,370.2),Vector2(0,1),2.6,AMBER)
    _post_sign(Vector2(286.0,369.3),"ЗМЕЙКА",Vector2(2.75,.65),46,AMBER,PI)

func _gates_and_posts() -> void:
    # Free vertical entrance (no low gantry) with two easily visible flags.
    for x: float in [225.0,250.8]:
        var y: float=terrain.sample(x,335.1)
        _box(Vector3(x,y+.22,335.1),Vector3(.68,.44,.81),INK)
        _box(Vector3(x,y+1.88,335.1),Vector3(.23,3.54,.22),STEEL)
        _box(Vector3(x+.43,y+3.10,335.1),Vector3(.94,.58,.083),AMBER)
        _box(Vector3(x+.43,y+3.10,335.044),Vector3(.74,.10,.018),INK)
    _post_sign(Vector2(217.1,334.7),"ПОЛИГОН ПРИЦЕПОВ",Vector2(6.6,.89),60,Color("#ffe6b4"),PI,2.25)
    _post_sign(Vector2(219.0,288.7),"ПРИЦЕПЫ  ↑",Vector2(3.1,.60),45,Color("#ffe6b4"),PI,1.75)
    for j: int in range(6):
        _stripe(Vector2(229.8+2.5*j,338.7),Vector2(230.9+2.5*j,338.7),AMBER,.37)
    for x: float in [191.8,289.6]:
        var z:=416.6
        var y: float=terrain.sample(x,z)
        var at:=Vector3(x,y,z)
        # Low pallet and support stack: only outside the turning borders.
        for r: int in range(3):
            _box(at+Vector3((r-1)*.52,.055,0),Vector3(.44,.11,1.10),STEEL)
        _box(at+Vector3(0,.27,0),Vector3(1.28,.32,.88),INK)
        _box(at+Vector3(0,.57,0),Vector3(1.23,.25,.83),STEEL)
        _box(at+Vector3(0,.705,0),Vector3(1.09,.07,.69),AMBER)

func _arrow(at: Vector2,forward: Vector2,size: float, color: Color) -> void:
    var hat:=at+forward*size*.48
    var rear:=at-forward*size*.49
    var across:=Vector2(-forward.y,forward.x)
    _stripe(rear,hat,color,.25)
    _stripe(hat,hat-forward*size*.42+across*size*.24,color,.25)
    _stripe(hat,hat-forward*size*.42-across*size*.24,color,.25)

func _stripe(a: Vector2,b: Vector2,c: Color,width := .19, dashed := false) -> void:
    var length:=a.distance_to(b)
    if length <= .001:
        return
    if dashed and length>4.0:
        const MARK:=1.6
        const GAP:=1.25
        for i: int in floori(length/(MARK+GAP))+1:
            var u := i*(MARK+GAP)
            var v := minf(length,u+MARK)
            if v-u>.2:
                _stripe(a.lerp(b,u/length),a.lerp(b,v/length),c,width)
        return
    var p := (a+b)*.5
    var y: float = terrain.sample(p.x,p.y)
    _box(Vector3(p.x,y+.035,p.y),Vector3(width,.015,length),c,atan2(b.x-a.x,b.y-a.y))

func _post_sign(p: Vector2,s: String,d: Vector2,fs: int,c: Color,yaw: float,h := 1.45) -> void:
    var base := Vector3(p.x,terrain.sample(p.x,p.y),p.y)
    for x: float in [-d.x*.35,d.x*.35]:
        _box(base+Vector3(x,h*.47,0).rotated(Vector3.UP,yaw),Vector3(.10,h*.94,.11),STEEL,yaw)
    _box(base+Vector3.UP*h,Vector3(d.x,d.y,.092),INK,yaw)
    _box(base+Vector3.UP*h+Vector3(0,0,.052).rotated(Vector3.UP,yaw),Vector3(d.x-.13,d.y-.105,.019),INK.lightened(.09),yaw)
    var l:=Label3D.new()
    l.text=s
    l.font_size=fs
    l.pixel_size=.0076
    l.outline_size=3
    l.modulate=c
    l.rotation.y=yaw
    l.position=base+Vector3(0,h,.067).rotated(Vector3.UP,yaw)
    l.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(l)

func _cone(p: Vector2) -> void:
    var h: float=terrain.sample(p.x,p.y)
    _box(Vector3(p.x,h+.05,p.y),Vector3(.52,.095,.52),INK)
    _place("cone",Vector3(p.x,h+.34,p.y),Vector3.ONE,CONE)
    _place("band",Vector3(p.x,h+.378,p.y),Vector3.ONE,CREAM)

func _box(p: Vector3,d: Vector3,c: Color,yaw := 0.0) -> void:
    _place("box",p,d,c,yaw)

func _place(kind: String,p: Vector3,d: Vector3,c: Color,yaw := 0.0) -> void:
    var key:=kind+":"+c.to_html()
    if not _items.has(key):
        _items[key]=[kind,c,[]]
    var basis:=Basis(Vector3.UP,yaw).scaled_local(d)
    _items[key][2].append(Transform3D(basis,p))

func _flush() -> void:
    for key: String in _items:
        var batch: Array=_items[key]
        var tint: Color=batch[1]
        if not _materials.has(tint):
            var mat:=StandardMaterial3D.new()
            mat.albedo_color=tint
            mat.roughness=.92
            _materials[tint]=mat
        var mm:=MultiMesh.new()
        mm.transform_format=MultiMesh.TRANSFORM_3D
        mm.mesh=_meshes[batch[0]]
        var transforms: Array=batch[2]
        mm.instance_count=transforms.size()
        for i: int in transforms.size():
            mm.set_instance_transform(i,transforms[i])
        var obj:=MultiMeshInstance3D.new()
        obj.name="Yard"+key.replace(":","")
        obj.multimesh=mm
        obj.material_override=_materials[tint]
        obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        add_child(obj,true)
    _items.clear()
