extends Node3D
## An optional freeroam job. All figures/door are visual; the van's physics shape is unchanged.
enum {SEARCHING,BOARDING,CARRYING,ALIGHTING}
const STOPS := [
    {"name":"Лесной выезд","park":Vector2(48,9),"yaw":-PI*.5,"curb":6.2},
    {"name":"Северный","park":Vector2(-349,-91),"yaw":PI*.5,"curb":5.5},
    {"name":"Тихая","park":Vector2(265,619),"yaw":-PI*.5,"curb":6.3}
]
const SHARK := "res://art/plush_shark.glb"
const DOOR := "res://art/van_door.glb"
const HINGE_POS := Vector3(.950,0.0,-.268) # see art/tools/build_van.py
const SEAT := Vector3(.48,1.00,1.19)
const OPEN_ANGLE := 1.24
const OPEN_TIME := .50
const EXIT_TIME := 1.60
const SERVICE_TIME := 2.13
const PALETTE := [Color("#df9b59"),Color("#e4c075"),Color("#b7a5d6")]
var stops: Array[Dictionary] = []
var waiting: Array[Node3D] = []
var world := Node3D.new()
var enabled := false
var state := SEARCHING
var pickup_index := -1
var target_index := -1
var last_stop := -1
var rides := 0
var hinge: Node3D
var door_art: Node3D
var passenger: Node3D
var dropped: Node3D
var dropped_left := 0.0
var elapsed := 0.0
var idle_time := 0.0
var blocked_side := false
var terrain: Node3D
var body: Node3D
var van: RigidBody3D
var signal_to_hud: Callable

func setup(course: Node3D, car: RigidBody3D, graphic: Node3D, notify: Callable) -> void:
    terrain = course
    van = car
    body = graphic
    signal_to_hud = notify
    world.name = "TaxiStops"
    add_child(world)
    world.hide()
    hinge = Node3D.new()
    hinge.name = "TaxiDoorHinge"
    hinge.position = HINGE_POS
    body.add_child(hinge)
    var door_scene: PackedScene = load(DOOR) if ResourceLoader.exists(DOOR) else null
    if door_scene != null:
        door_art = door_scene.instantiate()
        hinge.add_child(door_art)
        # GLB vertices are authored in the same frame as the static body.
        door_art.position = -HINGE_POS
    for i in STOPS.size():
        var s: Dictionary = STOPS[i].duplicate()
        var park: Vector2 = s.park
        var side := Vector3.RIGHT.rotated(Vector3.UP,s.yaw)
        var curb: Vector3 = Vector3(park.x,0,park.y) + side*float(s.curb)
        var anchor := ground(curb.x,curb.z)
        s["wait"] = anchor
        s["side"] = side
        stops.append(s)
        _build_stop(i,anchor,float(s.yaw),park)
        var shark := _shark(i)
        world.add_child(shark)
        shark.position = anchor+Vector3.UP*.43
        shark.rotation.y = float(s.yaw)+PI*.5
        waiting.append(shark)

func ground(x: float,z: float) -> Vector3:
    var height: float = terrain.sample(x,z)
    return Vector3(x,height,z)

func _piece(parent: Node3D, dims: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = dims
    instance.mesh = box
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = .86
    instance.material_override = m
    instance.position = at
    parent.add_child(instance)
    return instance

func _sign(parent: Node3D, caption: String, at: Vector3, angle: float, px: float, fs: int) -> void:
    var label := Label3D.new()
    label.text = caption
    label.position = at
    label.rotation.y = angle
    label.font_size = fs
    label.pixel_size = px
    label.outline_size = 3
    label.modulate = Color("#fff1cc")
    label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(label)

func _build_stop(i: int, p: Vector3, yaw: float, park: Vector2) -> void:
    var n := Node3D.new()
    n.position = p
    n.rotation.y = yaw+PI*.5
    world.add_child(n)
    var deep := Color("#253e42")
    var pale: Color = PALETTE[i]
    _piece(n,Vector3(3.1,.12,1.8),Vector3(.32,.04,.16),Color("#657677"))
    _piece(n,Vector3(3.15,.12,1.46),Vector3(0,2.24,.22),deep)
    _piece(n,Vector3(3.23,.055,1.49),Vector3(0,2.32,.22),pale)
    for x: float in [-1.40,1.40]:
        _piece(n,Vector3(.095,2.22,.095),Vector3(x,1.13,-.45),deep)
    _piece(n,Vector3(2.89,.78,.062),Vector3(0,1.67,-.45),Color("#648e94"))
    _piece(n,Vector3(1.37,.11,.44),Vector3(.45,.49,-.13),Color("#89684a"))
    _piece(n,Vector3(.10,.43,.33),Vector3(-.06,.24,-.13),deep)
    _piece(n,Vector3(.10,.43,.33),Vector3(.99,.24,-.13),deep)
    _piece(n,Vector3(2.53,.39,.10),Vector3(0,1.95,.96),deep)
    _sign(n,"АКУЛЬЕ ТАКСИ  •  %02d" % (i+1),Vector3(0,1.95,1.02),0.0,.008,22)
    _sign(n,"АКУЛЬЕ ТАКСИ",Vector3(0,1.95,-.50),PI,.008,22)
    # Segmented curb paint follows terrain and does not add a wheel collider.
    var basis := Basis(Vector3.UP,yaw)
    for j in 9:
        var local := basis*Vector3(1.74,0,(j-4)*.50)
        var pg := ground(park.x+local.x,park.y+local.z)
        var chip := _piece(world,Vector3(.145,.024,.31),pg+Vector3.UP*.048,pale)
        chip.rotation.y = yaw
    var board := Node3D.new()
    board.position = ground(park.x,park.y)+Vector3.UP*.08
    board.rotation.y = yaw
    world.add_child(board)
    for side: float in [-1,1]:
        _piece(board,Vector3(.84,.018,.13),Vector3(side*.93,0,2.1),pale)

func _shark(index: int) -> Node3D:
    var coat := Node3D.new()
    coat.name = "TaxiShark"
    var model: PackedScene = load(SHARK) if ResourceLoader.exists(SHARK) else null
    if model != null: coat.add_child(model.instantiate())
    # Colour-coded little taxi band. The existing floppy plush is untouched.
    var stripe := MeshInstance3D.new()
    var ring := TorusMesh.new()
    ring.inner_radius = .14
    ring.outer_radius = .176
    ring.rings = 16
    ring.ring_segments = 8
    stripe.mesh = ring
    stripe.rotation.z = PI*.5
    stripe.position = Vector3(-.165,-.005,0)
    stripe.scale = Vector3(.82,.76,1.02)
    var material := StandardMaterial3D.new()
    material.albedo_color = PALETTE[index]
    material.roughness = .77
    stripe.material_override = material
    coat.add_child(stripe)
    return coat

func set_enabled(value: bool) -> void:
    if enabled == value: return
    reset_ride()
    enabled = value
    world.visible = value
    if value: signal_to_hud.call("Такси: выбери голубую остановку на карте")

func reset_ride() -> void:
    if is_instance_valid(passenger): passenger.queue_free()
    if is_instance_valid(dropped): dropped.queue_free()
    passenger = null
    dropped = null
    state = SEARCHING
    target_index = -1
    pickup_index = -1
    last_stop = -1
    elapsed = 0.0
    blocked_side = false
    if is_instance_valid(hinge): hinge.rotation.y = 0.0
    for shark in waiting: shark.show()

func locked() -> bool:
    return state == BOARDING or state == ALIGHTING

func _distance(i: int) -> float:
    var xy: Vector2 = stops[i]["park"]
    var p := van.global_position
    return Vector2(p.x,p.z).distance_to(xy)

func _nearest() -> int:
    var near := -1
    for i in stops.size():
        if near < 0 or _distance(i)<_distance(near): near=i
    return near

func _parked(i: int) -> bool:
    if i < 0 or _distance(i) > 4.65 or van.linear_velocity.length() > .67:
        return false
    var s: Dictionary = stops[i]
    var wait: Vector3 = s["wait"]
    var door_inside := body.to_local(wait)
    if absf(door_inside.y) > 2.3 or body.global_basis.y.dot(Vector3.UP) < .82:
        return false
    blocked_side = door_inside.x < 1.5 or body.global_basis.x.dot(s["side"]) < .55
    return not blocked_side

func step(dt: float, can_taxi: bool) -> void:
    if not can_taxi:
        if enabled: set_enabled(false)
        return
    if not enabled: return
    idle_time += dt
    if is_instance_valid(dropped):
        dropped_left -= dt
        dropped.scale=Vector3.ONE*smoothstep(0.0,.38,dropped_left)
        if dropped_left<=0.0:
            dropped.queue_free()
            dropped=null
    for i in waiting.size():
        if not waiting[i].visible: continue
        waiting[i].position.y = float(stops[i]["wait"].y)+.43+.06*sin(idle_time*2.9+i)
        waiting[i].rotation.z = .07*sin(idle_time*2.0+i)
    blocked_side = false
    if state == SEARCHING:
        var near := _nearest()
        if last_stop >= 0 and _distance(last_stop)>11.0: last_stop=-1
        if near != last_stop and _parked(near):
            pickup_index=near
            waiting[near].hide()
            passenger=_shark(near)
            world.add_child(passenger)
            passenger.global_position=waiting[near].global_position
            passenger.rotation=waiting[near].rotation
            state=BOARDING
            elapsed=0.0
            signal_to_hud.call("Подожди: акула садится")
    elif state == CARRYING:
        passenger.position=SEAT+Vector3.UP*.013*sin(idle_time*3.4)
        passenger.rotation.z=lerpf(passenger.rotation.z,clampf(van.angular_velocity.y*.10,-.18,.18),minf(1.0,dt*7.0))
        if _parked(target_index):
            state=ALIGHTING
            elapsed=0.0
            signal_to_hud.call("Подожди: акула выходит")
    if locked():
        elapsed += dt
        hinge.rotation.y = OPEN_ANGLE * smoothstep(0.0,OPEN_TIME,elapsed)*(1.0-smoothstep(EXIT_TIME,SERVICE_TIME,elapsed))
        var is_boarding := state == BOARDING
        var q := smoothstep(OPEN_TIME*.83,EXIT_TIME,elapsed)
        _walk(q if is_boarding else 1.0-q,pickup_index if is_boarding else target_index)
        if elapsed >= SERVICE_TIME:
            if is_boarding:
                if passenger.get_parent()!=body: passenger.reparent(body,false)
                passenger.position=SEAT
                passenger.rotation=Vector3(0,-PI*.5,0)
                passenger.scale=Vector3.ONE*.65
                target_index=(pickup_index+1+(rides%2))%stops.size()
                state=CARRYING
                signal_to_hud.call("Акула на борту! Назначение отмечено на карте.")
            else:
                last_stop=target_index
                waiting[pickup_index].show()
                dropped=passenger
                dropped_left=2.7
                passenger=null
                state=SEARCHING
                rides+=1
                target_index=-1
                pickup_index=-1
                signal_to_hud.call("Поездка завершена!  ·  Доставлено: %d" % rides)

func _walk(t: float, i: int) -> void:
    var curb: Vector3 = stops[i]["wait"]
    if state==ALIGHTING:
        var exit_lane := curb+Vector3.BACK.rotated(Vector3.UP,stops[i]["yaw"])*1.17
        curb=ground(exit_lane.x,exit_lane.z)
    var parking_side := body.to_global(Vector3(1.62,.08,.40))
    var outside := ground(parking_side.x,parking_side.z)+Vector3.UP*.42
    var enter := body.to_global(Vector3(.90,.86,.26))
    var inside := body.to_global(Vector3(.38,.95,.33))
    var place := body.to_global(SEAT)
    var points := [curb+Vector3.UP*.43,outside,enter,inside,place]
    if passenger.get_parent()!=world: passenger.reparent(world,true)
    var a := mini(floori(t*4.0),3)
    var local := t*4.0-float(a)
    var p0: Vector3 = points[a]
    var p1: Vector3 = points[a+1]
    passenger.global_position=p0.lerp(p1,local)+Vector3.UP*.13*sin(t*PI)*pow(sin(t*PI*7.0),2.0)
    var d := p1-p0 if state==BOARDING else p0-p1
    var facing := atan2(d.z,-d.x)
    passenger.rotation.y=lerp_angle(passenger.rotation.y,facing,.16) if d.length_squared()>.001 else passenger.rotation.y
    passenger.rotation.z=.09*sin(t*TAU*3.0)*sin(t*PI)
    passenger.scale=Vector3.ONE*lerpf(1.0,.65,smoothstep(.35,.8,t))

func hud() -> String:
    if not enabled: return ""
    if state == BOARDING: return "ТАКСИ  ·  Посадка пассажира"
    if state == ALIGHTING: return "ТАКСИ  ·  Высадка пассажира"
    if blocked_side: return "ТАКСИ  ·  Поверни правый борт к остановке"
    if state == CARRYING: return "ТАКСИ  →  %s  ·  %d м" % [stops[target_index]["name"],roundi(_distance(target_index))]
    var i := _nearest()
    if i >= 0: return "ТАКСИ  ·  %s  ·  %d м" % [stops[i]["name"],roundi(_distance(i))]
    return "ТАКСИ  ·  Найди остановку"
