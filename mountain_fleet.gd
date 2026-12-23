extends Node3D
## Parking/swap logic deliberately owns no driving physics or world height function.
const Layout = preload("res://mountain_hangar_layout.gd")
const Art = preload("res://eight_by_eight_art.gd")
const Variants = preload("res://van_variants.gd")
const AxleArt = preload("res://axle_art.gd")
const STOCK_BODY = preload("res://art/bukhanka_body.glb")
const STOCK_DOOR = preload("res://art/bukhanka_taxi_door.glb")
const STOCK_WIPERS = preload("res://art/bukhanka_stock_wipers.glb")
const STOCK_WHEEL = preload("res://art/bukhanka_wheel.glb")
const NAMES := ["Буханка 8×8", "Головастик 8×8"]
const RETURN_TO_STOCK := 2
const AXLES := [-1.69,-0.64,0.64,1.69]
const RIDE_HEIGHT := 0.68
const STOCK_RIDE := 0.62

var parked: Array[StaticBody3D] = []
var _parking_solids: Array[CollisionShape3D] = []
var stock_display: StaticBody3D
var stock_collision: CollisionShape3D
var stock_art: Node3D
var stock_door: Node3D
var stock_wheels: Array[Node3D] = []
var active := -1

func setup() -> void:
    for variant in NAMES.size():
        var pad := _platform("ParkedEightByEight%d" % variant, Layout.slot_transform(variant), RIDE_HEIGHT)
        parked.append(pad)
        _parking_solids.append(_collider(pad,Vector3(2.58,2.52,4.52),Vector3(0,0.58,0)))
        var skin := Art.body(variant)
        pad.add_child(skin)
        Art.add_lenses(skin,variant)
        for z in AXLES:
            for x in [-0.98,0.98]:
                var wheel := Art.wheel()
                pad.add_child(wheel)
                wheel.position = Vector3(x,0.49-RIDE_HEIGHT,z)
        var sign := Label3D.new()
        sign.text = NAMES[variant]
        sign.font_size = 61
        sign.pixel_size = 0.0105
        sign.outline_size = 12
        sign.modulate = Color("#dbe5d2") if variant == 0 else Color("#f3ddae")
        sign.no_depth_test = false
        sign.rotation.y = PI
        pad.add_child(sign)
        sign.position = Vector3(0,2.52,0.0)

    stock_display = _platform("MountainVisitorStock",Layout.return_transform(),STOCK_RIDE)
    stock_collision = _collider(stock_display,Vector3(1.98,2.05,4.52),Vector3(0,0.64,0))
    stock_art = STOCK_BODY.instantiate() as Node3D
    stock_display.add_child(stock_art)
    stock_door = STOCK_DOOR.instantiate() as Node3D
    stock_art.add_child(stock_door)
    stock_art.add_child(STOCK_WIPERS.instantiate())
    Art.add_lenses(stock_art,-1)
    for z in [-1.15,1.15]:
        for x in [-0.74,0.74]:
            var w := STOCK_WHEEL.instantiate() as Node3D
            stock_art.add_child(w)
            w.position = Vector3(x,-0.24,z)
            stock_wheels.append(w)
    var axles := AxleArt.new()
    stock_art.add_child(axles)
    axles.park(-0.24)
    _set_presence(stock_display,stock_collision,false)

func _platform(label: String,tr: Transform3D,ride: float) -> StaticBody3D:
    var node := StaticBody3D.new()
    node.name = label
    node.add_to_group("SceneryCollision")
    add_child(node)
    node.global_transform = Transform3D(tr.basis,tr.origin + Vector3.UP*ride)
    return node

func _collider(node: StaticBody3D,dims: Vector3,at: Vector3) -> CollisionShape3D:
    var solid := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = dims
    solid.shape = box
    solid.position = at
    node.add_child(solid)
    return solid

func _set_presence(node: StaticBody3D,coll: CollisionShape3D,yes: bool) -> void:
    node.visible = yes
    coll.set_deferred("disabled",not yes)

func select_transform(index: int) -> Transform3D:
    if index == RETURN_TO_STOCK:
        return Layout.visitor_transform()
    var pad := Layout.slot_transform(index)
    return Transform3D(pad.basis,pad.origin + pad.basis.z*6.4)

func exit_transform(index: int) -> Transform3D:
    var at := select_transform(index)
    return Transform3D(Basis(Vector3.UP,PI)*at.basis,
        at.origin + Vector3.UP*(STOCK_RIDE if index==RETURN_TO_STOCK else RIDE_HEIGHT))

func candidate(pos: Vector3) -> int:
    if not is_instance_valid(stock_display) or absf(pos.y-Layout.FLOOR_TOP)>2.1:
        return -1
    var best := INF
    var selected := -1
    for i in [0,1,RETURN_TO_STOCK]:
        if i==active or (i==RETURN_TO_STOCK and active<0):
            continue
        var local := select_transform(i).affine_inverse()*pos
        if absf(local.x)>(2.9 if i!=RETURN_TO_STOCK else 3.5) or absf(local.z)>4.4:
            continue
        var score := Vector2(local.x,local.z).length_squared()
        if score<best:
            best=score
            selected=i
    return selected

func target_name(index: int) -> String:
    return "обычная Буханка" if index==RETURN_TO_STOCK else String(NAMES[index])

func set_active(variant: int,stock_trim: int) -> void:
    if active<0 and variant>=0:
        Variants.decorate(stock_art,stock_wheels,stock_door,stock_trim)
    active=variant
    for i in parked.size():
        _set_presence(parked[i],_parking_solids[i],i!=active)
    _set_presence(stock_display,stock_collision,active>=0)
