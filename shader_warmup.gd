extends Node
## A shader is compiled when something is first drawn with it, on a phone for seconds. At the
## start this node draws the start view by day and with the lamps on, and every registered material by
## day, under a copy of the splash with the tree paused, and removes what it made. What the start view
## shows needs no registration; register the material of every new effect that can show up later,
## with `add` or with `add_tree`. Each new shader costs seconds of a first start on a weak phone, so
## what lies elsewhere in the world is left to its first visit.
signal finished

const SPLASH_BACK := Color(0.016,0.02,0.012) # boot_splash/bg_color
const PER_FRAME := 8    # samples of one frame, so that the app stays responsive
const SIZE := 0.1       # metres, the longest side of a sample
const DISTANCE := 3.0   # metres in front of the camera, where a sample is drawn without `beside`

var count := 0
var beside: Node3D # the samples are drawn here: the lamps that reach a mesh shape its shader
var running := false # the cover is up and the tree is paused
var done := false
var draws := DisplayServer.get_name()!="headless" # no renderer: there is no frame to wait for
var frame_drawn: Signal = RenderingServer.frame_post_draw # a test without a renderer gives its own
var _samples: Array[Dictionary] = []
var _keys := {}
var _shaders := {}
var _lamps: Array[Light3D] = []

## `mesh` should have the vertex format that the material will be drawn with.
func add(material: Material, mesh: Mesh = null) -> void:
    _register(material,mesh,false,false,true)

## Registers what `root` and the nodes under it draw: meshes, MultiMeshes and particles.
func add_tree(root: Node) -> void:
    var nodes := root.find_children("*","GeometryInstance3D",true,false)
    if root is GeometryInstance3D:
        nodes.append(root)
    for node: GeometryInstance3D in nodes:
        var shadow := node.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        var mesh: Mesh = null
        var instanced := node is MultiMeshInstance3D or node is CPUParticles3D
        if node is MeshInstance3D or node is CPUParticles3D:
            mesh = node.mesh
        elif node is MultiMeshInstance3D and node.multimesh!=null:
            mesh = node.multimesh.mesh
        if mesh==null:
            continue
        for surface in mesh.get_surface_count():
            var material := node.material_override
            if material==null and node is MeshInstance3D:
                material = node.get_active_material(surface)
            if material==null:
                material = mesh.surface_get_material(surface)
            var custom: bool = node is CPUParticles3D or (node is MultiMeshInstance3D and node.multimesh.use_custom_data)
            _register(material,mesh,instanced,custom,shadow)

## A light that will join the sun later: its copy lights the second pass.
func add_lamp(light: Light3D) -> void:
    _lamps.append(light)

func has(material: Material) -> bool:
    return material!=null and _shaders.has(_shader_of(material))

## A PC has no warm-up. What would freeze its picture later, at the press of a key, is drawn once in the very first
## picture, behind the splash. The material must show nothing now; `mesh` has the vertex format it will be drawn with.
static func draw_once(parent: Node3D, material: Material, mesh: Mesh) -> void:
    if DisplayServer.get_name()=="headless":
        return
    var speck := MeshInstance3D.new()
    speck.name = "FirstDraw"
    speck.mesh = mesh
    speck.material_override = material
    speck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    speck.custom_aabb = AABB(Vector3.ONE*-2000.0,Vector3.ONE*4000.0) # wherever the camera looks
    parent.add_child(speck)
    RenderingServer.frame_post_draw.connect(speck.queue_free,CONNECT_ONE_SHOT)

func run(camera: Camera3D) -> void:
    if done or running:
        return
    running = true
    # A browser keeps no shader cache: the warm-up would be paid at every load of the page.
    if not OS.has_feature("web"):
        await _draw(camera)
    let_go()
    running = false
    done = true
    finished.emit()

## Drops the materials and meshes: after the run, or where there will be none. Otherwise what another
## profile has replaced would stay in memory. `count` and `has` still answer.
func let_go() -> void:
    _samples.clear()

func _draw(camera: Camera3D) -> void:
    var was_paused := get_tree().paused
    var mode := process_mode
    process_mode = Node.PROCESS_MODE_ALWAYS
    if draws:
        get_tree().paused = true # the van, the sounds and the controls wait
    var cover := _make_cover()
    var lamps: Array[Light3D] = []
    for source in _lamps:
        var lamp := source.duplicate() as Light3D
        camera.add_child(lamp)
        lamp.transform = Transform3D.IDENTITY
        lamps.append(lamp)
    var nodes: Array[GeometryInstance3D] = []
    for i in _samples.size():
        var node := _make_sample(_samples[i],i%PER_FRAME)
        camera.add_child(node)
        if is_instance_valid(beside):
            node.global_position += beside.global_position-camera.to_global(Vector3(0,0,-DISTANCE))
        nodes.append(node)
    # The world behind the cover is drawn too: with the lamps on, real geometry takes
    # combinations of lights (the cabin lamp with the headlights) that no sample has.
    for lit in [false,true]:
        for lamp in lamps:
            lamp.visible = lit
        # The samples by day only, a trade-off: a lamp pass over them costs about 1.1 s of a first
        # start on the M12. Without it short freezes remain at the first night and winter night.
        var shown: Array = [] if lit else nodes
        for first in range(0,maxi(shown.size(),1),PER_FRAME):
            for i in range(first,mini(first+PER_FRAME,shown.size())):
                nodes[i].visible = true
            if draws:
                await frame_drawn
            for i in range(first,mini(first+PER_FRAME,shown.size())):
                nodes[i].visible = false
    for node: Node in nodes+lamps:
        node.free()
    cover.free()
    process_mode = mode
    get_tree().paused = was_paused

func _make_cover() -> CanvasLayer:
    var layer := CanvasLayer.new()
    layer.layer = 128
    add_child(layer)
    var back := ColorRect.new()
    back.color = SPLASH_BACK
    layer.add_child(back)
    back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var picture := TextureRect.new()
    picture.texture = load("res://art/splash.png") # not preloaded: it goes with the cover
    picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    back.add_child(picture)
    picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    return layer

func _make_sample(sample: Dictionary, slot: int) -> GeometryInstance3D:
    var mesh: Mesh = sample.mesh
    var node: GeometryInstance3D
    if sample.instanced:
        var many := MultiMesh.new()
        many.transform_format = MultiMesh.TRANSFORM_3D
        many.use_colors = true
        many.use_custom_data = sample.custom
        many.mesh = mesh
        many.instance_count = 1
        many.set_instance_transform(0,Transform3D.IDENTITY)
        many.set_instance_color(0,Color.WHITE)
        var batch := MultiMeshInstance3D.new()
        batch.multimesh = many
        node = batch
    else:
        var single := MeshInstance3D.new()
        single.mesh = mesh
        node = single
    node.material_override = sample.material
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sample.shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var box := mesh.get_aabb()
    var shrink := SIZE/maxf(box.get_longest_axis_size(),0.001)
    var at := Vector3((slot%4-1.5)*SIZE*1.5,(floori(slot/4.0)-0.5)*SIZE*1.5,-DISTANCE)
    node.transform = Transform3D(Basis.from_scale(Vector3.ONE*shrink),at-box.get_center()*shrink)
    node.visible = false
    return node

func _register(material: Material, mesh: Mesh, instanced: bool, custom: bool, shadow: bool) -> void:
    if material==null:
        return
    var shader: Variant = _shader_of(material)
    _shaders[shader] = true
    var key := [shader,_format(mesh),instanced,custom,shadow]
    if _keys.has(key):
        return
    _keys[key] = true
    var used: Mesh = mesh
    if used==null:
        used = QuadMesh.new()
    _samples.append({"material":material,"mesh":used,"instanced":instanced,"custom":custom,"shadow":shadow})
    count += 1

## Materials with one shader compile once. A StandardMaterial3D builds its shader from its flags
## and enums; colours, numbers and textures are only the values that the shader reads.
## A shader goes by its id: the keys stay, and must not keep it in memory.
static func _shader_of(material: Material) -> Variant:
    if material is ShaderMaterial:
        return material.shader.get_instance_id() if material.shader!=null else 0
    var flags: Array = [material.get_class()]
    for property in material.get_property_list():
        if property.usage&PROPERTY_USAGE_STORAGE and property.type in [TYPE_BOOL,TYPE_INT] and property.name!="render_priority":
            flags.append(material.get(property.name))
    return str(flags)

static func _format(mesh: Mesh) -> Variant:
    if mesh is ArrayMesh:
        return mesh.surface_get_format(0)
    return "" if mesh==null else mesh.get_class()
