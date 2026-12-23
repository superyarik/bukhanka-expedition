extends Node3D
## Shared garage inventory; swaps trim on the one live vehicle so input/physics stay wired.
const Variants = preload("res://van_variants.gd")
const EightArt = preload("res://eight_by_eight_art.gd")
const BusPlate = preload("res://bus_plate.gd")
const BusRoutes = preload("res://bus_routes.gd")
const AxleArt = preload("res://axle_art.gd")
const BODY = preload("res://art/bukhanka_body.glb")
const DOOR = preload("res://art/bukhanka_taxi_door.glb")
const WHEEL = preload("res://art/bukhanka_wheel.glb")
const WIPERS = preload("res://art/bukhanka_stock_wipers.glb")
const GARAGES := [Vector2(-369,-108),Vector2(284,627)]
const TRIM_NAMES := ["Олива","Серая","Экспедиция","Mint"]
const STRIPE := [Color("#8d985b"),Color("#c1c6cc"),Color("#f2814e"),Color("#97cead")]
const BAY_SPACING := 3.04
const PARKING_OFFSET := 7.0
const PARKING_HALF_WIDTH := 2.10
var slots: Array[int] = [1,2,3]
var parked: Array[Node3D] = []
var slot_vis: Array[Dictionary] = []
var active_id := 0
var stored_grime: Array[float] = [0.0,0.0,0.0,0.0]
var course: Node3D
var car: Vehicle
var body: Node3D
var door: Node3D
var grime: Node
var live_gear: Node3D
var wheels: Array[Node3D] = []
var bboxes: Array[CollisionShape3D] = []

func setup(terrain: Node3D, vehicle: Vehicle, art: Node3D, taxi_door: Node3D, coating: Node) -> void:
    course = terrain
    car = vehicle
    body = art
    door = taxi_door
    grime = coating
    for w: Wheel in car.wheel_array:
        wheels.append(w.wheel_node)
    for i in GARAGES.size()*3:
        _build_display(i)
    for g: Vector2 in GARAGES:
        _build_apron(g)
    # The Expedition carries extra metalwork. Its wider physical envelope retracts when
    # the decorative gear gets out of the way of flight/drift hardware.
    for shape_data in [
        [Vector3(1.67,0.45,0.16),Vector3(0,0.45,-2.27)],
        [Vector3(0.78,0.73,0.33),Vector3(-0.18,0.86,2.30)],
        [Vector3(1.51,0.15,3.52),Vector3(0,1.92,0.09)]
    ]:
        var coll := CollisionShape3D.new()
        var box := BoxShape3D.new()
        box.size = shape_data[0]
        coll.shape = box
        coll.position = shape_data[1]
        coll.disabled = true
        car.add_child(coll)
        bboxes.append(coll)

func _bay_x(index: int) -> float:
    return GARAGES[floori(index/3.0)].x+(index%3-1)*BAY_SPACING

func approach(index: int) -> Vector2:
    return Vector2(_bay_x(index),GARAGES[floori(index/3.0)].y-8.5)

func is_parking_area(world: Vector3) -> bool:
    for g: Vector2 in GARAGES:
        if absf(world.x-g.x-PARKING_OFFSET)<=PARKING_HALF_WIDTH and world.z>=g.y-13.6 and world.z<=g.y+4.27:
            return true
    return false

func candidate(world: Vector3) -> int:
    if is_parking_area(world):
        return -1
    var p := Vector2(world.x,world.z)
    var selected := -1
    var best := INF
    for gi in GARAGES.size():
        var center: Vector2 = GARAGES[gi]
        if absf(p.x-center.x)>5.27 or p.y<center.y-13.6 or p.y>center.y-4.1:
            continue
        if absf(world.y-course.sample(p.x,p.y))>2.75:
            continue
        for column in 3:
            var i := gi*3+column
            var d := approach(i).distance_squared_to(p)
            if d<best:
                best = d
                selected = i
    return selected

func swap_at(index: int) -> Vector3:
    assert(index>=0 and index<parked.size())
    var i := index%3
    var next := slots[i]
    stored_grime[active_id] = grime.level
    slots[i] = active_id
    active_id = next
    live_gear = Variants.decorate(body,wheels,door,active_id)
    if is_instance_valid(live_gear):
        grime.add_gear(live_gear)
        Variants.transform_gear(live_gear,0.0,0.0)
    grime.set_grime(stored_grime[active_id])
    for g in GARAGES.size():
        _update_parked(g*3+i)
    var point := Vector2(_bay_x(index),GARAGES[floori(index/3.0)].y-6.72)
    return Vector3(point.x,course.sample(point.x,point.y)+0.62,point.y)

func update_modes(flight_blend: float, drift_blend: float) -> void:
    if is_instance_valid(live_gear):
        Variants.transform_gear(live_gear,flight_blend,drift_blend)
    var solids := active_id==2 and maxf(flight_blend,drift_blend)<0.035
    for coll in bboxes:
        if coll.disabled==solids:
            coll.set_deferred("disabled",not solids)

func _build_display(index: int) -> void:
    var x := _bay_x(index)
    var z: float = GARAGES[floori(index/3.0)].y+0.6
    var floor_y: float = course.sample(x,z)
    var stage := StaticBody3D.new()
    stage.name = "ParkedBukhanka%d" % index
    stage.add_to_group("SceneryCollision")
    add_child(stage)
    stage.position = Vector3(x,floor_y+0.57,z)
    parked.append(stage)
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(1.98,2.05,4.52)
    shape.shape = box
    shape.position = Vector3(0,0.64,0)
    stage.add_child(shape)
    var van := BODY.instantiate() as Node3D
    stage.add_child(van)
    var static_door := DOOR.instantiate() as Node3D
    van.add_child(static_door)
    van.add_child(WIPERS.instantiate())
    EightArt.add_lenses(van,-1)
    var plate := BusPlate.make(0)
    van.add_child(plate)
    var rolling: Array[Node3D] = []
    for side in [-1,1]:
        for ax in [-1,1]:
            var wheel := WHEEL.instantiate() as Node3D
            van.add_child(wheel)
            wheel.position = Vector3(side*0.74,-0.18,ax*1.15)
            rolling.append(wheel)
    var axles := AxleArt.new()
    van.add_child(axles)
    axles.park(-0.18)
    var sign := Label3D.new()
    sign.font_size = 34
    sign.pixel_size = 0.0105
    sign.outline_size = 5
    sign.rotation.y = PI
    add_child(sign)
    sign.position = Vector3(x,floor_y+2.86,z-4.56)
    slot_vis.append({"art":van,"door":static_door,"wheels":rolling,"sign":sign,"hitbox":box,"plate":plate})
    _update_parked(index)

func _update_parked(index: int) -> void:
    var variant: int = slots[index%3]
    parked[index].set_meta("trim",variant)
    var payload := slot_vis[index]
    Variants.decorate(payload.art,payload.wheels,payload.door,variant)
    BusPlate.set_number(payload.plate,BusRoutes.VAN_ROUTE[variant])
    payload.sign.text = TRIM_NAMES[variant]
    payload.sign.modulate = STRIPE[variant].lightened(0.24)
    payload.hitbox.size = Vector3(2.07,2.22,4.77) if variant==2 else Vector3(1.98,2.05,4.52)

func _stripe(x: float,z: float,size: Vector3,c: Color) -> void:
    var shape := BoxMesh.new()
    shape.size = size
    var m := StandardMaterial3D.new()
    m.albedo_color = c
    m.emission_enabled = true
    m.emission = c
    m.emission_energy_multiplier = 0.23
    shape.material = m
    var part := MeshInstance3D.new()
    part.mesh = shape
    part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(part)
    part.position = Vector3(x,course.sample(x,z)+0.029,z)

func _build_apron(g: Vector2) -> void:
    var stripe := Color("#dcd3a3")
    for j in 4:
        _stripe(g.x-4.58+3.04*j,g.y-8.0,Vector3(0.09,0.024,7.0),stripe)
    for j in 3:
        _stripe(g.x+float(j-1)*BAY_SPACING,g.y-10.95,Vector3(1.85,0.025,0.12),stripe)
    var sign := Label3D.new()
    sign.text = "ГАРАЖ • СМЕНА МАШИНЫ"
    sign.font_size = 36
    sign.pixel_size = 0.010
    sign.outline_size = 6
    sign.rotation.y = PI
    sign.modulate = Color("#d9eee9")
    add_child(sign)
    sign.position = Vector3(g.x,course.sample(g.x,g.y)+3.42,g.y-4.71)
    var parking_sign := sign.duplicate() as Label3D
    parking_sign.text = "СТОЯНКА"
    parking_sign.modulate = Color("#d9eee9")
    parking_sign.position.x += PARKING_OFFSET
    add_child(parking_sign)
    for side: float in [-1.0,1.0]:
        _stripe(g.x+PARKING_OFFSET+side*1.43,g.y-7.7,Vector3(0.10,0.024,6.6),Color("#b7ded3"))
    var light := OmniLight3D.new()
    light.light_color = Color("#ffebc5")
    light.light_energy = 1.50
    light.omni_range = 9.0
    add_child(light)
    light.position = sign.position+Vector3(0,-0.71,1.01)

    var parking_light := light.duplicate() as OmniLight3D
    parking_light.position = Vector3(g.x+PARKING_OFFSET, sign.position.y-0.65, g.y+0.60)
    parking_light.light_color = Color("#c7ebdb")
    parking_light.light_energy = 1.05
    parking_light.omni_range = 5.5
    add_child(parking_light)
