extends Node
## A shader is compiled when something is first drawn with it, on a phone for seconds. At the
## start this node draws every registered material once, by day and with the lamps on, under a
## copy of the splash with the tree paused, and removes what it made. Register every new material
## of an effect or of the start area: with `add`, or let `add_tree` find it on a node. A shader that
## is only seen far from the start is left to its first visit: each costs seconds of the start.
signal finished

const SPLASH = preload("res://art/splash.png")
const SPLASH_BACK := Color(0.016,0.02,0.012) # boot_splash/bg_color
const PER_FRAME := 8    # samples of one frame, so that the app stays responsive
const SIZE := 0.1       # metres, the longest side of a sample
const LAYER := 1<<19    # a render layer of its own for the samples and the lamps
const DISTANCE := 3.0   # metres in front of the camera: inside the sun shadow and the lamp cone

var count := 0
var running := false # the cover is up and the tree is paused
var done := false
var _samples: Array[Dictionary] = []
var _keys := {}
var _shaders := {}
var _signatures := {}      # material -> signature: reading the flags of one costs on a phone
static var _flags := {}    # material class -> names of its flags and enums
var _lamps: Array[Light3D] = []

## `mesh` should have the vertex format that the material will be drawn with.
func add(material: Material, mesh: Mesh = null) -> void:
    _register(material,mesh,false,false,true)

## Registers what `root` and the nodes under it draw: meshes, MultiMeshes, particles and 3D
## labels. With a `reach`, only the nodes whose box comes that close to `around`.
func add_tree(root: Node, around := Vector3.ZERO, reach := INF) -> void:
    var nodes := root.find_children("*","GeometryInstance3D",true,false)
    if root is GeometryInstance3D:
        nodes.append(root)
    for node: GeometryInstance3D in nodes:
        if reach<INF:
            var box := node.global_transform*node.get_aabb()
            if around.distance_to(around.clamp(box.position,box.end))>reach:
                continue
        var shadow := node.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        var overlay := node.material_overlay
        var mesh: Mesh = null
        var instanced := false
        var custom := false
        if node is MeshInstance3D:
            mesh = node.mesh
        elif node is MultiMeshInstance3D:
            mesh = node.multimesh.mesh if node.multimesh!=null else null
            instanced = true
        elif node is CPUParticles3D:
            mesh = node.mesh
            instanced = true
            custom = true
        elif node is Label3D or node is Sprite3D:
            _register_node(node)
        if mesh==null:
            continue
        for surface in mesh.get_surface_count():
            var material := node.material_override
            if material==null and node is MeshInstance3D:
                material = node.get_active_material(surface)
            if material==null:
                material = mesh.surface_get_material(surface)
            _register(material,mesh,instanced,custom,shadow)
        _register(overlay,mesh,instanced,custom,false)

## A light that will join the sun later: its copy lights the samples of the second pass.
func add_lamp(light: Light3D) -> void:
    _lamps.append(light)

func has(material: Material) -> bool:
    return material!=null and _shaders.has(_shader_of(material))

func run(camera: Camera3D) -> void:
    if done or running:
        return
    running = true
    # A browser keeps no shader cache: the warm-up would be paid at every load of the page.
    if not OS.has_feature("web"):
        await _draw(camera)
    running = false
    done = true
    finished.emit()

func _draw(camera: Camera3D) -> void:
    var draws := DisplayServer.get_name()!="headless" # no renderer: there is no frame to wait for
    var was_paused := get_tree().paused
    var mode := process_mode
    process_mode = Node.PROCESS_MODE_ALWAYS
    if draws:
        get_tree().paused = true # the van, the sounds and the controls wait
    var cover := _make_cover()
    # A camera also drops the lights of the layers that it does not see: the sun joins the layer.
    var suns := camera.get_tree().root.find_children("*","DirectionalLight3D",true,false)
    var sun_layers := suns.map(func(sun: DirectionalLight3D) -> int: return sun.layers)
    for sun: DirectionalLight3D in suns:
        sun.layers |= LAYER
    var mask := camera.cull_mask
    var lamps: Array[Light3D] = []
    for source in _lamps:
        var lamp := source.duplicate() as Light3D
        camera.add_child(lamp)
        lamp.transform = Transform3D.IDENTITY
        lamp.layers = LAYER
        lamps.append(lamp)
    var nodes: Array[GeometryInstance3D] = []
    for i in _samples.size():
        var node := _make_sample(_samples[i],i%PER_FRAME)
        node.layers = LAYER
        camera.add_child(node)
        nodes.append(node)
    for lit in [false,true]:
        for lamp in lamps:
            lamp.visible = lit
        for first in range(0,nodes.size(),PER_FRAME):
            # The first frame also draws the world as the camera sees it: with the lamps on, real
            # geometry takes combinations of lights (the cabin lamp too) that no sample has.
            camera.cull_mask = mask|LAYER if first==0 else LAYER
            for i in range(first,mini(first+PER_FRAME,nodes.size())):
                nodes[i].visible = true
            if draws:
                await RenderingServer.frame_post_draw
            for i in range(first,mini(first+PER_FRAME,nodes.size())):
                nodes[i].visible = false
    for node: Node in nodes+lamps:
        node.free()
    cover.free()
    camera.cull_mask = mask
    for i in suns.size():
        suns[i].layers = sun_layers[i]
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
    picture.texture = SPLASH
    picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    back.add_child(picture)
    picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    return layer

func _make_sample(sample: Dictionary, slot: int) -> GeometryInstance3D:
    var at := Vector3((slot%4-1.5)*SIZE*1.5,(slot/4-0.5)*SIZE*1.5,-DISTANCE)
    var node: GeometryInstance3D
    if sample.has("node"):
        node = (sample.node as Node).duplicate(0) as GeometryInstance3D
        node.transform = Transform3D(Basis.IDENTITY,at)
        node.visibility_range_end = 0.0
    else:
        var mesh: Mesh = sample.mesh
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
        var scale := SIZE/maxf(box.get_longest_axis_size(),0.001)
        node.transform = Transform3D(Basis.from_scale(Vector3.ONE*scale),at-box.get_center()*scale)
    node.visible = false
    return node

func _register(material: Material, mesh: Mesh, instanced: bool, custom: bool, shadow: bool) -> void:
    if material==null:
        return
    var pass_material := material
    while pass_material!=null:
        var shader: Variant = _shader_of(pass_material)
        _shaders[shader] = true
        var key := [shader,_format(mesh),instanced,custom,shadow]
        if not _keys.has(key):
            _keys[key] = true
            var used: Mesh = mesh
            if used==null:
                used = QuadMesh.new()
            _samples.append({"material":pass_material,"mesh":used,"instanced":instanced,"custom":custom,"shadow":shadow})
            count += 1
        pass_material = pass_material.next_pass

func _register_node(node: GeometryInstance3D) -> void:
    var key := [node.get_class(),node.get("billboard"),node.get("shaded"),node.get("alpha_cut"),node.get("no_depth_test"),node.get("fixed_size"),node.get("double_sided")]
    if not _keys.has(key):
        _keys[key] = true
        _samples.append({"node":node})
        count += 1

## Materials with one shader compile once. A StandardMaterial3D builds its shader from its flags
## and enums; colours, numbers and textures are only the values that the shader reads.
func _shader_of(material: Material) -> Variant:
    if material is ShaderMaterial:
        return material.shader
    if not _signatures.has(material):
        var kind := material.get_class()
        if not _flags.has(kind):
            _flags[kind] = material.get_property_list().filter(func(p: Dictionary) -> bool:
                return p.usage&PROPERTY_USAGE_STORAGE and p.type in [TYPE_BOOL,TYPE_INT] and p.name!="render_priority"
                ).map(func(p: Dictionary) -> String: return p.name)
        _signatures[material] = str([kind]+_flags[kind].map(func(flag: String) -> Variant: return material.get(flag)))
    return _signatures[material]

static func _format(mesh: Mesh) -> Variant:
    if mesh is ArrayMesh:
        return mesh.surface_get_format(0)
    return "" if mesh==null else mesh.get_class()
