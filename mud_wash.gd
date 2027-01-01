extends Node3D
const Yard = preload("res://mud_wash_layout.gd")
const CYCLE := 5.2
const IDLE_WAIT := 0.55
const WASH_GREEN := Color("#298780")
const WHITE := Color("#dae6d6")
const STEEL := Color("#314649")
const AMBER := Color("#e6ba56")
var course: Node3D
var banner: Label3D
var jets := Node3D.new()
var sprays: Array[CPUParticles3D] = []
var lamp_mesh: MeshInstance3D
var beacon := StandardMaterial3D.new()
var active := false
var stopped := 0.0
var elapsed := 0.0
var before := 0.0
var completed := 0
var original_height := 0.0
var shower_sound := AudioStreamPlayer3D.new()
var previous_status := ""

func build(terrain: Node3D) -> void:
    course = terrain
    var p := Vector3(Yard.WASH.x,course.sample(Yard.WASH.x,Yard.WASH.y),Yard.WASH.y)
    original_height = p.y
    _block(p+Vector3(0,0.025,0),Vector3(5.5,0.06,9.3),Color("#657776"))
    for s: float in [-1,1]:
        _block(p+Vector3(s*2.29,1.56,0),Vector3(.34,3.10,.75),STEEL,true)
        _block(p+Vector3(s*2.29,1.63,-0.43),Vector3(.47,3.05,.14),WASH_GREEN)
        _block(p+Vector3(s*1.40,0.065,0),Vector3(.08,.02,8.8),AMBER)
        _block(p+Vector3(s*1.66,0.064,0),Vector3(.31,.025,7.9),STEEL)
        for i in 12:
            _block(p+Vector3(s*1.66,.08,(float(i)-5.5)*.62),Vector3(.32,.021,.12),Color("#9aa295"))
    _block(p+Vector3(0,3.13,0),Vector3(5.2,.26,.88),STEEL)
    _block(p+Vector3(0,3.17,-.50),Vector3(5.35,.67,.16),WASH_GREEN)
    _text(p+Vector3(0,3.18,-.60),"АВТОМОЙКА",PI,0.014)
    _text(p+Vector3(0,3.14,.47),"ВЫЕЗД",0.0,0.011)
    _block(p+Vector3(0,0.063,-2.16),Vector3(2.84,.022,.14),WHITE)
    _block(p+Vector3(2.76,.66,-3.48),Vector3(.39,1.31,.45),STEEL)
    lamp_mesh=_block(p+Vector3(2.76,1.41,-3.48),Vector3(.31,.18,.31),WHITE)
    beacon.emission_enabled=true
    lamp_mesh.material_override=beacon
    banner=_text(p+Vector3(0,2.78,-.59),"",PI,0.008)
    _status("ОСТАНОВИСЬ ПОД АРКОЙ",Color("#78dfaa"))
    jets.name = "WaterRig"
    jets.position = p
    add_child(jets)
    for side: float in [-1,1]:
        for y: float in [0.59,1.27,1.98]:
            _nozzle(Vector3(side*2.00,y,0),Vector3(-side,-0.18,0))
    _nozzle(Vector3(-0.62,2.94,0),Vector3(0.17,-1,0))
    _nozzle(Vector3(0.62,2.94,0),Vector3(-0.17,-1,0))
    _puddle(Vector2(226.5,-203.2),Vector2(3.9,5.1),15.37)
    _puddle(Vector2(231.1,-197.1),Vector2(2.8,2.4),15.36)
    _puddle(Vector2(224.1,-193.0),Vector2(2.7,2.6),15.36)
    for i in 5:
        var at := Vector2(216.1+float(i)*.14,-210.0+float(i)*4.4)
        _block(Vector3(at.x,course.sample(at.x,at.y)+.39,at.y),Vector3(.11,.79,.11),Color("#ae783a"))
    _block(Vector3(223.4,16.9,-213.2),Vector3(4.0,.62,.16),Color("#633c29"))
    _text(Vector3(223.4,16.91,-213.30),"ГРЯЗЕВАЯ ЯМА",PI,.010)
    shower_sound.stream = _noise_loop()
    shower_sound.position = p+Vector3.UP*2.3
    shower_sound.max_distance = 31.0
    shower_sound.unit_size = 3.2
    shower_sound.volume_db = -12.0
    add_child(shower_sound)
    _water(false)

func _block(pos: Vector3,dims: Vector3,c: Color,solid:=false) -> MeshInstance3D:
    var mesh := MeshInstance3D.new()
    mesh.position=pos
    var b := BoxMesh.new()
    b.size=dims
    mesh.mesh=b
    var mat := StandardMaterial3D.new()
    mat.albedo_color=c
    mat.roughness=0.82
    mesh.material_override=mat
    add_child(mesh)
    if solid:
        var body := StaticBody3D.new()
        body.add_to_group("Road")
        var col := CollisionShape3D.new()
        var box := BoxShape3D.new()
        box.size=dims
        col.shape=box
        mesh.add_child(body)
        body.add_child(col)
    return mesh

func _text(pos: Vector3,txt: String,yaw: float,pixel: float) -> Label3D:
    var label := Label3D.new()
    label.text=txt
    label.position=pos
    label.rotation.y=yaw
    label.font_size=64
    label.pixel_size=pixel
    label.outline_size=5
    label.modulate=Color("#fff0c8")
    label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(label)
    return label

func _puddle(at: Vector2, dims: Vector2, y: float) -> void:
    var body := MeshInstance3D.new()
    var m := CylinderMesh.new()
    m.height=0.018
    m.radial_segments=24
    body.mesh=m
    body.scale=Vector3(dims.x,1,dims.y)*Vector3(2,1,2)
    body.position=Vector3(at.x,y,at.y)
    var mat := StandardMaterial3D.new()
    mat.albedo_color=Color("#4c392e")
    mat.roughness=.23
    mat.metallic=.07
    body.material_override=mat
    body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(body)

func _nozzle(at: Vector3, vector: Vector3) -> void:
    var spray := CPUParticles3D.new()
    spray.position = at
    spray.direction = vector.normalized()
    spray.amount = 34
    spray.lifetime = .39
    spray.preprocess = 0.06
    spray.spread = 20.0
    spray.initial_velocity_min = 4.1
    spray.initial_velocity_max = 6.4
    spray.scale_amount_min = .32
    spray.scale_amount_max = .86
    spray.gravity = Vector3(0,-6.8,0)
    spray.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var droplet := SphereMesh.new()
    droplet.radius=.033
    droplet.height=.096
    droplet.radial_segments=4
    droplet.rings=2
    var mat := StandardMaterial3D.new()
    mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.vertex_color_use_as_albedo=true # it has none: one shader with the bright pieces of prop_batch.gd
    mat.albedo_color=Color("#b9e8ed")
    droplet.material=mat
    spray.mesh=droplet
    spray.emitting=false
    jets.add_child(spray)
    sprays.append(spray)

func _noise_loop() -> AudioStreamWAV:
    var rng := RandomNumberGenerator.new()
    rng.seed = 1817
    var pcm := PackedByteArray()
    pcm.resize(32000)
    var l := 0.0
    for i in 16000:
        var q := rng.randf_range(-1.0,1.0)
        l = 0.93*l+0.07*q
        var h := (q-l)*0.20+l*0.55
        h *= minf(1.0,minf(float(i),float(15999-i))/128.0)
        pcm.encode_s16(i*2,int(h*22000.0))
    var sample := AudioStreamWAV.new()
    sample.format=AudioStreamWAV.FORMAT_16_BITS
    sample.mix_rate=16000
    sample.loop_mode=AudioStreamWAV.LOOP_FORWARD
    sample.loop_end=16000
    sample.data=pcm
    return sample

func water_visible() -> bool:
    return jets.visible and sprays[0].emitting

func _water(on: bool) -> void:
    jets.visible=on
    for p: CPUParticles3D in sprays:
        p.emitting=on
    if on:
        shower_sound.play()
    else:
        shower_sound.stop()

func _status(txt: String,c: Color) -> void:
    if previous_status==txt:
        return
    previous_status=txt
    banner.text=txt
    banner.modulate=c
    beacon.albedo_color=c
    beacon.emission=c
    beacon.emission_energy_multiplier=0.64

func step(dt: float, car: Vehicle, grime: Node, allowed: bool, audible: bool, notify: Callable) -> void:
    var xz := Vector2(car.position.x,car.position.z)
    shower_sound.volume_db = -12.0 if audible else -80.0
    if allowed and Yard.wetness(xz)>0.005:
        var contact := 0.0
        for wheel: Wheel in car.wheel_array:
            if not wheel.is_colliding() or wheel.spring_force<20.0:
                continue
            var point := wheel.last_collision_point
            var wet := Yard.wetness(Vector2(point.x,point.z))
            var rolling := absf(wheel.spin*wheel.tire_radius)
            var moving := maxf(absf(wheel.local_velocity.z),rolling*.60)
            contact += smoothstep(0.26,4.2,moving)*wet*0.25
        if contact>0.0:
            grime.set_grime(grime.level+dt*contact*0.30)
    var aligned := absf(car.global_basis.z.z)>0.88
    var eligible := allowed and aligned and Yard.PARK.has_point(xz) and absf(car.position.y-original_height)<1.5 and car.get_wheel_contact_count()>=3
    var slow := car.linear_velocity.length()<0.45
    if active and (not eligible or car.linear_velocity.length()>0.95):
        active=false
        stopped=0.0
        _water(false)
        _status("МОЙКА ПРЕРВАНА",AMBER)
        notify.call("Мойка прервана")
    if not active:
        if not eligible or not slow:
            stopped=0.0
            if not eligible and previous_status!="ОСТАНОВИСЬ ПОД АРКОЙ":
                _status("ОСТАНОВИСЬ ПОД АРКОЙ",Color("#78dfaa"))
            return
        if grime.level<0.03:
            _status("КУЗОВ ЧИСТЫЙ",Color("#78dfaa"))
            return
        stopped += dt
        if stopped<IDLE_WAIT:
            return
        active=true
        elapsed=0.0
        before=grime.level
        _water(true)
        notify.call("Автомойка включена. Подожди под аркой.")
    elapsed += dt
    var part := clampf(elapsed/CYCLE,0.0,1.0)
    jets.position.z=Yard.WASH.y+lerpf(-2.16,2.16,ease(part,0.91))
    grime.set_grime(before*(1.0-part))
    _status("МОЙКА %d%%" % mini(100,5*floori(part*20)),Color("#87d8f3"))
    if elapsed>=CYCLE:
        active=false
        stopped=0.0
        completed+=1
        grime.set_grime(0.0)
        _water(false)
        _status("ГОТОВО",Color("#78dfaa"))
        notify.call("Буханка чистая")
