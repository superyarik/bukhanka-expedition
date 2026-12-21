extends Node3D
const Site = preload("res://drift_layout.gd")
var terrain: Node3D

func build(course: Node3D) -> void:
    terrain = course
    var white := Color("#deddd1")
    var amber := Color("#e0a84a")
    var blue := Color("#399eac")
    # Open apron and painted inner routes: all cones and markings are visual.
    for side in [-1,1]:
        var x: float = 290.0+side*49.2
        _ground_box(x,181.5,Vector3(0.23,0.038,81.0),white)
        _ground_box(290.0+side*29.1,140.0,Vector3(40.0,0.038,0.23),white)
        _ground_box(290.0+side*29.1,222.5,Vector3(40.0,0.038,0.23),white)
        for i in 7:
            _cone(Vector2(x,147.2+i*11.4),amber)
        for i in 4:
            _cone(Vector2(290.0+side*(12.0+i*10.0),140.4),amber)
    for center in [Vector2(268.0,182.0),Vector2(312.0,182.0)]:
        for i in 28:
            var a := TAU*float(i)/28.0
            var p: Vector2 = center+Vector2(cos(a),sin(a))*11.6
            _ground_box(p.x,p.y,Vector3(1.30,0.040,0.17),amber,-a-PI/2.0)
        _ground_box(center.x,center.y,Vector3(2.7,0.041,0.22),white)
        _ground_box(center.x,center.y,Vector3(0.22,0.041,2.7),white)
    for i in 7:
        _ground_box(286.4+i*1.2,137.45,Vector3(0.60,0.043,1.3),blue)
    for side in [-1,1]:
        var p := Vector2(290.0+side*6.2,135.6)
        var y: float = terrain.sample(p.x,p.y)
        _box(Vector3(p.x,y+1.79,p.y),Vector3(0.30,3.55,0.32),blue)
        _box(Vector3(p.x,y+0.20,p.y),Vector3(0.78,0.40,0.76),Color("#353946"))
    _box(Vector3(290.0,Site.ELEVATION+3.67,135.6),Vector3(12.85,0.8,0.38),Color("#202d3c"))
    _sign("ДРИФТ-ПОЛИГОН",Vector3(290.0,Site.ELEVATION+3.68,135.34),PI)
    _sign("ДРИФТ-ПОЛИГОН",Vector3(290.0,Site.ELEVATION+3.68,135.86),0.0)
    var sedge: float = terrain.sample(271.0,94.0)
    _box(Vector3(271.0,sedge+1.13,94.0),Vector3(0.13,2.25,0.15),Color("#3c4958"))
    _box(Vector3(271.0,sedge+2.10,94.0),Vector3(3.05,0.58,0.16),Color("#263542"))
    _sign("ДРИФТ  ↑",Vector3(271.0,sedge+2.10,93.89),PI,40)

func _sign(value: String, p: Vector3, yaw: float, pixels := 54) -> void:
    var l := Label3D.new()
    l.text = value
    l.font_size = pixels
    l.pixel_size = 0.012
    l.modulate = Color("#d0f0ee")
    l.outline_size = 0
    add_child(l)
    l.position = p
    l.rotation.y = yaw

func _ground_box(x: float,z: float,d: Vector3,c: Color,yaw := 0.0) -> void:
    var p := Vector3(x,terrain.sample(x,z)+0.029+d.y*0.5,z)
    _box(p,d,c).rotation.y = yaw

func _cone(p: Vector2,c: Color) -> void:
    var h: float = terrain.sample(p.x,p.y)
    _box(Vector3(p.x,h+0.06,p.y),Vector3(0.48,0.10,0.48),Color("#262a2d"))
    var cone := CylinderMesh.new()
    cone.bottom_radius = 0.23
    cone.top_radius = 0.052
    cone.height = 0.57
    cone.radial_segments = 10
    _render(cone,Vector3(p.x,h+0.33,p.y),c)
    var ring := CylinderMesh.new()
    ring.top_radius = 0.122
    ring.bottom_radius = 0.146
    ring.height = 0.092
    ring.radial_segments = 10
    _render(ring,Vector3(p.x,h+0.37,p.y),Color("#e2ddc8"))

func _box(p: Vector3,d: Vector3,c: Color) -> MeshInstance3D:
    var m := BoxMesh.new()
    m.size = d
    return _render(m,p,c)

func _render(mesh: Mesh,p: Vector3,c: Color) -> MeshInstance3D:
    var inst := MeshInstance3D.new()
    inst.mesh = mesh
    var material := StandardMaterial3D.new()
    material.albedo_color = c
    material.roughness = 0.9
    inst.material_override = material
    add_child(inst)
    inst.position = p
    return inst
