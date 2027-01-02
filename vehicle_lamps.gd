extends Node3D
const EightArt = preload("res://eight_by_eight_art.gd")
## Glow comes from the original split lens materials; spot lights illuminate the world.
var beams: Array[SpotLight3D] = []
var reverse_pool: SpotLight3D
var tail_pool: SpotLight3D
var fog_beams: Array[SpotLight3D] = []
var fog_front_lenses: Array[MeshInstance3D] = []
var fog_rear_lens: MeshInstance3D
## Round and rectangular glass of each front fog lamp, sharing one material.
var fog_glass: Array[Array] = []
var headlights_on := true
## Energy of one long beam in full night; MobileQuality raises it on phones.
var beam_energy := 13.5
## False on phones: the red pool behind the van lights the ground only while braking.
var running_tail_pool := true
var fog_on := false
## True while the car hovers: the fog beams stay off so the car keeps within the light budget.
var airborne := false
var groups := {}
var last_energy := {}
var turn := 0.0
var release_left := 0.0
var blink_time := 0.0

func setup(body: Node3D) -> void:
    if is_instance_valid(body):
        for m in body.find_children("*","MeshInstance3D",true,false):
            _material_lenses(m as MeshInstance3D)
        EightArt.flute_headlamps(body)
    var m := EightArt.lamp_mounts(-1)
    for side in [-1.0,1.0]:
        var beam := _spot("LongBeam",m.head[0 if side<0.0 else 1],Vector3(-0.070,side*0.025,0),132.0,23.0,Color("#fff6e3"))
        beam.spot_attenuation = 0.94
        beam.spot_angle_attenuation = 1.6
        beam.shadow_enabled = side<0.0
        beam.shadow_bias = 4.0 # it reaches far: with less, walls and rocks a few metres away shade themselves in stripes
        beams.append(beam)
    reverse_pool = _spot("ReverseGroundLight",m.reverse,Vector3(-0.21,PI,0),14.5,50.0,Color("#eaf3ff"))
    tail_pool = _spot("TailGroundLight",Vector3(0,m.tail[0].y,m.tail_z),Vector3(-0.38,PI,0),5.6,58.0,Color("#ff2418"))

func _spot(label: String,p: Vector3,r: Vector3,reach: float,cone: float,tint: Color) -> SpotLight3D:
    var node := SpotLight3D.new()
    node.name = label
    node.light_color = tint
    node.spot_range = reach
    node.spot_angle = cone
    node.spot_attenuation = 0.77
    node.spot_angle_attenuation = 1.2
    node.shadow_enabled = false
    add_child(node,true)
    node.position = p
    node.rotation = r
    node.hide()
    return node

func _material_lenses(m: MeshInstance3D) -> void:
    for i in m.mesh.get_surface_count():
        var material := m.get_active_material(i) as StandardMaterial3D
        if material == null or not material.resource_name.begins_with("vanlamp_"):
            continue
        var id := material.resource_name.trim_prefix("vanlamp_").get_slice("__",0)
        var clone := material.duplicate() as StandardMaterial3D
        clone.cull_mode = BaseMaterial3D.CULL_BACK # nobody sees a lens from behind: one shader for all that glows
        clone.emission_enabled = true
        clone.emission = Color("#fff9e8") if id=="head" or id=="reverse" else (Color("#ff2919") if id=="tail" or id=="stop" else Color("#ff991c"))
        clone.emission_energy_multiplier = 0.0
        add_lens(clone,id)
        m.set_surface_override_material(i,clone)

## Registers a lens material so `_glow(id)` drives its emission.
func add_lens(material: StandardMaterial3D, id: String) -> void:
    var collection: Array = groups.get(id,[])
    collection.append(material)
    groups[id] = collection
    # a lens added later must start at the group's current brightness, `_glow` skips unchanged values
    material.emission_energy_multiplier = energy(id)

func set_headlights(on: bool) -> void:
    headlights_on = on

func set_fog(on: bool) -> void:
    fog_on = on

func set_airborne(on: bool) -> void:
    airborne = on

## Moves the long beams (left, right) and the rear ground pools to a vehicle's lamps.
## The stock van's own points are `EightArt.lamp_mounts(-1)`.
func set_mounts(head: Array[Vector3], tail_y: float, tail_z: float, reverse: Vector3) -> void:
    for i in mini(beams.size(),head.size()):
        beams[i].position = head[i]
    tail_pool.position = Vector3(0,tail_y,tail_z)
    reverse_pool.position = reverse+Vector3(0,0,0.02)

## Fog lamps at the bumpers (a round or rectangular pair at the front, one red bar at the rear left) and one wide, low beam per front lamp.
## Safe to call again for another vehicle: the existing lenses and beams are moved, never added twice.
## The lenses ride on `art` (the vehicle's skin, banked in flight), the beams stay on the lamps node.
func mount_fog(front: Array[Vector3], rear: Vector3, art: Node3D = null, is_round := true) -> void:
    var holder: Node3D = art if is_instance_valid(art) else self
    if fog_front_lenses.is_empty():
        for p in front:
            var round_fog_glass := EightArt.round_glass(0.068)
            var flat_fog_glass := EightArt.flat_glass(Vector2(0.165,0.08))
            var lens := _lens_mesh("FogLensFront",round_fog_glass,Color("#ffd873"),"fog_front")
            var glass := lens.mesh.surface_get_material(0) as StandardMaterial3D
            EightArt.flute_glow(glass)
            flat_fog_glass.surface_set_material(0,glass)
            lens.add_child(EightArt.fog_front_case(true))
            lens.add_child(EightArt.fog_front_case(false))
            fog_front_lenses.append(lens)
            fog_glass.append([round_fog_glass,flat_fog_glass])
            var beam := _spot("FogBeam",p,Vector3(-0.12,0,0),28.0,62.0,Color("#ffe9a8"))
            beam.spot_attenuation = 1.1
            fog_beams.append(beam)
        var bar := BoxMesh.new()
        bar.size = Vector3(0.145,0.065,0.02)
        fog_rear_lens = _lens_mesh("FogLensRear",bar,Color("#ff1a0c"),"fog_rear")
        fog_rear_lens.add_child(EightArt.fog_rear_case())
    for lens in fog_front_lenses+[fog_rear_lens]:
        if lens.get_parent()!=holder:
            lens.reparent(holder,false)
    for i in mini(fog_front_lenses.size(),front.size()):
        fog_front_lenses[i].position = front[i]
        fog_front_lenses[i].mesh = fog_glass[i][0 if is_round else 1]
        fog_front_lenses[i].get_node("FogCaseRound").visible = is_round
        fog_front_lenses[i].get_node("FogCaseFlat").visible = not is_round
        fog_beams[i].position = front[i]+Vector3(0,0,-0.05)
    fog_rear_lens.position = rear

func _lens_mesh(label: String, mesh: Mesh, tint: Color, id: String) -> MeshInstance3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = tint.darkened(0.45)
    material.roughness = 0.25
    material.emission_enabled = true
    material.emission = tint
    material.emission_energy_multiplier = 0.0
    mesh.surface_set_material(0,material)
    var node := MeshInstance3D.new()
    node.name = label
    node.mesh = mesh
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(node,true)
    add_lens(material,id)
    return node

func energy(id: String) -> float:
    return float(last_energy.get(id,0.0))

func _glow(id: String, strength: float) -> void:
    if is_equal_approx(energy(id),strength):
        return
    last_energy[id] = strength
    for m: StandardMaterial3D in groups.get(id,[]):
        m.emission_energy_multiplier = strength

func _power(beam: SpotLight3D,strength: float) -> void:
    beam.visible = strength>0.015
    if beam.visible:
        beam.light_energy = strength

## Lenses work day and night, like a real car driving with dipped beams on: head and
## running lights, stop, reversing and turn signals. Only the light-casting beams and
## ground pools follow `night`; in sunlight they would be invisible and cost a pass.
func advance(dt: float, night: float, brake: bool, backing: bool, steer: float) -> void:
    var lit := smoothstep(0.0,0.52,night)
    var want := signf(steer) if absf(steer)>0.30 else 0.0
    if want != 0.0:
        if want!=turn:
            blink_time = 0.0
            turn = want
        release_left = 0.34
    else:
        release_left = maxf(0.0,release_left-dt)
        if release_left==0.0:
            turn = 0.0
    blink_time = fposmod(blink_time+dt,0.72)
    var pulse := 1.0 if blink_time<0.38 else 0.0
    var left := pulse if turn>0.0 else 0.0
    var right := pulse if turn<0.0 else 0.0
    var base := 1.0 if headlights_on else 0.0
    _glow("head",2.9*base)
    # The rear corner cluster of a van, top to bottom: turn signal, tail lamp, stop lamp. The third stop lamp at the
    # roof is in the same group.
    # `rear` is for bodies and trailers with one red lamp per side doing both jobs.
    _glow("tail",0.62*base)
    _glow("stop",2.85 if brake else 0.0)
    _glow("rear",2.85 if brake else 0.62*base)
    _glow("reverse",2.03 if backing else 0.0)
    _glow("corner_l",0.32*base+left*2.45)
    _glow("corner_r",0.32*base+right*2.45)
    _glow("blinker_l",left*2.45)
    _glow("blinker_r",right*2.45)
    _glow("fog_front",2.4 if fog_on else 0.0)
    _glow("fog_rear",2.2 if fog_on else 0.0)
    for beam in beams:
        _power(beam,lit*beam_energy if headlights_on else 0.0)
    for beam in fog_beams:
        _power(beam,lit*6.0 if fog_on and not airborne else 0.0)
    _power(tail_pool,lit*(1.9 if brake else (0.26*base if running_tail_pool else 0.0)))
    _power(reverse_pool,lit*2.35 if backing else 0.0)
