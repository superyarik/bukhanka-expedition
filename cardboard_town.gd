extends Node3D
## Thin panels are visual pieces; only the real van can trip a structure.
## All the small debris shares one bounded MultiMesh and never blocks wheels.
const CENTER := Vector2(218,-55)
const RESTORE_DISTANCE := 105.0
const HOUSES := 12 # the entry arch is not a house
const MAX_CHIPS := 256
const KRAFT := Color("#bd8958")
const INK := Color("#574333")
const TAPE := Color("#e0c18c")
const PALE := Color("#f0daae")
const PALETTE := [Color("#73938c"), Color("#ba6549"), Color("#cf9a40"), Color("#63828e")]
const CHIP_COLORS := [Color("#dfad72"),Color("#c39161"),Color("#f0ce99"),Color("#82aaa0"),Color("#d07f5b")]
var terrain: Node3D
var buildings := Node3D.new()
var debris := MultiMeshInstance3D.new()
var rng := RandomNumberGenerator.new()
var cube := BoxMesh.new()
var materials: Dictionary = {}
var structures: Dictionary = {}
var chips: Array[Dictionary] = []
var flying_panels: Array[Dictionary] = []
var sound_slots: Array[AudioStreamPlayer3D] = []
var next_sound := 0
var van: Vehicle
var restoration_pending := false
var broken_total := 0 # structures smashed since the start, rebuilt ones count again

func build(course: Node3D) -> void:
    terrain = course
    rng.seed = 4521313
    buildings.name = "Buildings"
    add_child(buildings)
    debris.name = "Debris"
    debris.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var white := StandardMaterial3D.new()
    white.vertex_color_use_as_albedo = true
    white.roughness = 0.96
    var torn_edge := PrismMesh.new()
    torn_edge.material = white
    var instances := MultiMesh.new()
    instances.transform_format = MultiMesh.TRANSFORM_3D
    instances.use_colors = true
    instances.mesh = torn_edge
    instances.instance_count = MAX_CHIPS
    instances.visible_instance_count = 0
    instances.custom_aabb = AABB(Vector3(145,-2,-127),Vector3(146,72,144))
    debris.multimesh = instances
    add_child(debris)
    var wav := preload("res://audio/cardboard_crumple.wav")
    for i in 4:
        var player := AudioStreamPlayer3D.new()
        player.stream = wav
        player.max_distance = 56.0
        player.unit_size = 8.0
        player.volume_db = -4.0
        add_child(player)
        sound_slots.append(player)
    _structure("StarterHouse",Vector2(0,0),Vector3(7.6,4.0,6.6),0.0,"ПОЧТА",0)
    _structure("Kiosk",Vector2(0,-26),Vector3(5.5,2.7,4.1),0.0,"ЧАЙ",1)
    _structure("Lookout",Vector2(0,19),Vector3(4.0,6.1,4.1),0.0,"01",2)
    _structure("Workshop",Vector2(-16,-8),Vector3(9.7,3.8,7.0),PI*0.5,"ГАРАЖ",3)
    _structure("Cinema",Vector2(16,-8),Vector3(9.2,4.8,7.2),-PI*0.5,"КИНО",1)
    _structure("Depot",Vector2(-29,-22),Vector3(9.0,4.2,8.0),0.0,"СКЛАД",2)
    _structure("Boxes",Vector2(30,-24),Vector3(7.0,3.5,5.9),PI,"ХРУПКОЕ",0)
    _structure("HouseWest",Vector2(-16,10),Vector3(6.0,4.5,5.8),0.0,"14",2)
    _structure("HouseEast",Vector2(17,12),Vector3(6.6,3.6,6.9),PI,"23",3)
    _structure("Barn",Vector2(-30,20),Vector3(8.7,4.0,8.1),PI*0.5,"САРАЙ",1)
    _structure("MiniMart",Vector2(30,23),Vector3(6.4,3.3,6.1),PI,"ЛАВКА",2)
    _structure("TicketStand",Vector2(12,33),Vector3(3.1,3.05,3.2),0.0,"БИЛЕТЫ",0)
    _arch(Vector2(0,35))
    set_physics_process(false)

## Houses that lie in pieces now; the entry arch is not one of them.
func houses_broken() -> int:
    var broken := 0
    for building: Area3D in structures:
        broken += int(building.get_meta("broken") and building.name!=&"EntryArch")
    return broken

func _mat(c: Color) -> StandardMaterial3D:
    if not materials.has(c):
        var m := StandardMaterial3D.new()
        m.albedo_color = c
        m.roughness = 0.97
        materials[c] = m
    return materials[c]

func _box(parent: Node3D, at: Vector3, dims: Vector3, color: Color) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    node.mesh = cube
    node.material_override = _mat(color)
    node.position = at
    node.scale = dims
    parent.add_child(node)
    return node

func _label(parent: Node3D, caption: String, p: Vector3, size: float, color: Color, yaw := 0.0) -> void:
    var label := Label3D.new()
    label.text = caption
    label.font_size = 64
    label.pixel_size = size
    label.position = p
    label.rotation.y = yaw
    label.modulate = color
    label.outline_size = 0
    label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(label)

func _panel(building: Area3D, p: Vector3, dims: Vector3, color: Color, angles := Vector3.ZERO) -> Node3D:
    var panel := Node3D.new()
    panel.position = p
    panel.rotation = angles
    building.get_node("Panels").add_child(panel)
    _box(panel,Vector3.ZERO,dims,color)
    panel.set_meta("home",panel.transform)
    return panel

func _base(id: String, at: Vector2, dimensions: Vector3, yaw: float, full_hitbox := true) -> Area3D:
    var p := CENTER+at
    var area := Area3D.new()
    area.name = id
    area.position = Vector3(p.x,terrain.sample(p.x,p.y)-0.055,p.y)
    area.rotation.y = yaw
    area.collision_layer = 0
    area.collision_mask = 2
    area.monitorable = false
    area.set_meta("broken",false)
    if full_hitbox:
        _hitbox(area,Vector3.UP*dimensions.y*0.5,dimensions)
    var panels := Node3D.new()
    panels.name = "Panels"
    area.add_child(panels)
    buildings.add_child(area)
    structures[area] = panels
    area.body_entered.connect(_struck.bind(area))
    return area

func _hitbox(area: Area3D, at: Vector3, dims: Vector3) -> void:
    var box := BoxShape3D.new()
    box.size = dims
    var shape := CollisionShape3D.new()
    shape.shape = box
    shape.position = at
    area.add_child(shape)

func _structure(id: String, at: Vector2, dims: Vector3, yaw: float, title: String, idx: int) -> void:
    var w := dims.x
    var h := dims.y
    var d := dims.z
    var accent: Color = PALETTE[idx]
    var site := _base(id,at,Vector3(w,h+0.7,d),yaw)
    for side: float in [-1,1]:
        var face := _panel(site,Vector3(0,h*0.5,side*(d*0.5-0.045)),Vector3(w,h,0.09),KRAFT.lightened(0.06 if side>0.0 else 0.0),Vector3(0,0 if side>0 else PI,0))
        for xx: float in [-0.46,0.46]:
            _box(face,Vector3(xx*w,0,0.053),Vector3(0.16,h,0.015),TAPE)
        _box(face,Vector3(0,-h*0.37,0.054),Vector3(w*0.91,0.045,0.016),INK)
        _box(face,Vector3(0,h*0.29,0.059),Vector3(w*0.68,0.57,0.022),accent)
        _label(face,title,Vector3(0,h*0.29,0.078),minf(0.0085,w/maxf(1,title.length())*0.013),PALE)
        _box(face,Vector3(0,-h*0.22,0.063),Vector3(w*0.19,h*0.55,0.023),INK)
        _box(face,Vector3(0,-h*0.22,0.078),Vector3(w*0.15,h*0.51,0.011),KRAFT.darkened(0.14))
        for x: float in [-0.28,0.28]:
            var window := Vector3(x*w,0,0.065)
            _box(face,window,Vector3(w*0.19,h*0.23,0.023),INK)
            _box(face,window+Vector3(0,0,0.016),Vector3(w*0.155,h*0.185,0.012),accent.lightened(0.18))
            _box(face,window+Vector3(0,0,0.026),Vector3(0.046,h*0.188,0.008),TAPE)
    for side: float in [-1,1]:
        var wall := _panel(site,Vector3(side*(w*0.5-0.047),h*0.5,0),Vector3(d-0.19,h,0.09),KRAFT.darkened(0.07),Vector3(0,side*PI*0.5,0))
        _box(wall,Vector3(0,h*0.39,0.054),Vector3(d*0.98,0.13,0.016),TAPE)
        _box(wall,Vector3(0,0,0.054),Vector3(d*0.32,h*0.26,0.015),PALE)
        _label(wall,"↑  ↑",Vector3(0,0.04,0.073),0.0075,INK)
        for rib in 8:
            _box(wall,Vector3(-d*0.43+rib*0.064,-h*0.24,0.063),Vector3(0.021,0.31+float(rib%3)*0.064,0.018),INK)
    # Opposed shipping-box flaps, visibly distinct from a solid roof.
    for side: float in [-1,1]:
        var roof := _panel(site,Vector3(side*w*0.259,h+w*0.056,0),Vector3(w*0.559,0.12,d+0.55),accent.darkened(0.18),Vector3(0,0,-0.175*side))
        _box(roof,Vector3(0,0.07,0),Vector3(0.20,0.021,d+0.50),TAPE)
        for edge: float in [-1,1]:
            _box(roof,Vector3(0,0.02,edge*(d*0.5+0.276)),Vector3(w*0.551,0.067,0.027),KRAFT.lightened(0.26))
            for rib in 9:
                _box(roof,Vector3((float(rib)-4.0)*w*0.055,0.02,edge*(d*0.5+0.293)),Vector3(0.021,0.061,0.009),KRAFT.darkened(0.37))
    if id == "Cinema" or id == "Workshop" or id == "Kiosk":
        var awning := _panel(site,Vector3(0,h*0.53,d*0.5+0.48),Vector3(w*0.89,0.10,1.05),accent,Vector3(0.16,0,0))
        for i in 4:
            _box(awning,Vector3((float(i)-1.5)*w*0.21,0.068,0),Vector3(w*0.10,0.016,1.06),TAPE)

func _arch(at: Vector2) -> void:
    var gate := _base("EntryArch",at,Vector3(10.4,4.7,0.78),0.0,false)
    for s: float in [-1,1]:
        var leg_at := Vector3(s*4.68,1.95,0)
        _hitbox(gate,leg_at,Vector3(0.70,3.9,0.7))
        var leg := _panel(gate,leg_at,Vector3(0.70,3.9,0.7),KRAFT)
        _box(leg,Vector3(0,0,0.365),Vector3(0.14,3.9,0.022),TAPE)
    _hitbox(gate,Vector3(0,4.05,0),Vector3(10.55,1.02,0.61))
    var top := _panel(gate,Vector3(0,4.05,0),Vector3(10.55,1.02,0.61),PALETTE[0])
    _label(top,"КАРТОННЫЙ ГОРОДОК",Vector3(0,0,0.335),0.0098,PALE)
    _label(top,"ПРОЕЗЖАЙ НАСКВОЗЬ",Vector3(0,0,-0.335),0.0088,PALE,PI)

func _struck(body: Node3D, building: Area3D) -> void:
    if not body is Vehicle or body.name != "Van" or building.get_meta("broken"):
        return
    var actual := body as Vehicle
    var movement := actual.linear_velocity
    var planar := Vector3(movement.x,0,movement.z)
    if planar.length() < 0.18:
        return
    _impact(actual, building, planar)

func _impact(actual: Vehicle, building: Area3D, planar: Vector3) -> void:
    van = actual
    restoration_pending = true
    building.set_meta("broken",true)
    broken_total += 1
    var direction := planar.normalized().rotated(Vector3.UP,-building.rotation.y)
    var speed := clampf(planar.length(),2.0,19.0)
    for part: Node3D in structures[building].get_children():
        var outward := Vector3(part.position.x,0,part.position.z).normalized()
        flying_panels.append({"part":part,"home":part.transform,"v":direction*(2.0+speed*0.33)+outward*rng.randf_range(1.0,4.0)+Vector3.UP*rng.randf_range(1.3,4.1),"spin":Vector3(rng.randf_range(-4.5,4.5),rng.randf_range(-4.5,4.5),rng.randf_range(-4.5,4.5)),"age":0.0})
    var origin := building.position+Vector3.UP*1.6
    var heading := planar.normalized()
    for i in mini(32,MAX_CHIPS-chips.size()):
        var spread := Vector3(rng.randf_range(-1,1),0,rng.randf_range(-1,1)).normalized()
        chips.append({"p":origin+spread*rng.randf_range(0.1,1.9)+Vector3.UP*rng.randf_range(-0.2,1.3),"v":heading*(2.8+speed*.32)+spread*rng.randf_range(1.6,6.2)+Vector3.UP*rng.randf_range(2.4,7.3),"rot":Vector3(rng.randf(),rng.randf(),rng.randf())*TAU,"spin":Vector3(rng.randf_range(-9,9),rng.randf_range(-9,9),rng.randf_range(-9,9)),"scale":Vector3(rng.randf_range(.12,.43),rng.randf_range(.013,.034),rng.randf_range(.10,.51)),"color":CHIP_COLORS[i%CHIP_COLORS.size()],"life":rng.randf_range(0.85,1.65)})
    _show_chips()
    var sound := sound_slots[next_sound]
    next_sound = (next_sound+1)%sound_slots.size()
    sound.position = origin
    sound.pitch_scale = rng.randf_range(0.89,1.15)
    sound.play()
    set_physics_process(true)

func _physics_process(dt: float) -> void:
    for i in range(flying_panels.size()-1,-1,-1):
        var p := flying_panels[i]
        p.age += dt
        var item: Node3D = p.part
        if p.age < 2.4:
            p.v += Vector3.DOWN*10.0*dt
            item.position += p.v*dt
            item.rotation += p.spin*dt
            if item.position.y < 0.10:
                item.position.y = 0.10
                if p.v.y < 0.0:
                    p.v = Vector3(p.v.x*0.77,-p.v.y*0.19,p.v.z*0.77)
                    p.spin *= 0.76
        else:
            item.hide()
            item.transform = p.home
            flying_panels.remove_at(i)
    for i in range(chips.size()-1,-1,-1):
        var p := chips[i]
        p.life -= dt
        if p.life <= 0.0:
            chips.remove_at(i)
            continue
        p.v += Vector3.DOWN*7.9*dt
        p.p += p.v*dt
        p.rot += p.spin*dt
        if p.p.y < 18.59:
            p.p.y = 18.59
            p.v = Vector3(p.v.x*0.91,absf(p.v.y)*0.17,p.v.z*0.91)
    _show_chips()
    if restoration_pending and is_instance_valid(van) and Vector2(van.position.x,van.position.z).distance_to(CENTER)>RESTORE_DISTANCE:
        _restore()
    if not restoration_pending and flying_panels.is_empty() and chips.is_empty():
        set_physics_process(false)

func _show_chips() -> void:
    for i in chips.size():
        var p := chips[i]
        var shrink := minf(1.0,p.life*5.0)
        debris.multimesh.set_instance_transform(i,Transform3D(Basis.from_euler(p.rot).scaled_local(p.scale*shrink),p.p))
        debris.multimesh.set_instance_color(i,p.color)
    debris.multimesh.visible_instance_count = chips.size()

func _restore() -> void:
    for building: Area3D in structures:
        if not building.get_meta("broken"):
            continue
        building.set_meta("broken",false)
        for panel: Node3D in structures[building].get_children():
            panel.transform = panel.get_meta("home")
            panel.show()
    flying_panels.clear()
    chips.clear()
    debris.multimesh.visible_instance_count = 0
    restoration_pending = false
