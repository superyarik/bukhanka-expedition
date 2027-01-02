extends Node
## A shader is compiled when something is first drawn with it, on a phone and in a browser for a long time. At the
## start this node draws the start view and every registered material, by day and with the lamps on, under a copy
## of the splash with the tree paused, and removes what it made. `add_kinds` finds all that is on a node of
## the world; a material that gets its node later needs `add`. Each new shader costs seconds of a first start on a
## weak phone: give a new material the flags of one that is there, if it looks the same.
const MobileQuality = preload("res://mobile_quality.gd")
signal finished

const SPLASH_BACK := Color(0.016,0.02,0.012) # boot_splash/bg_color
const PER_FRAME := 8    # samples of one frame, in two places each, so that the app stays responsive
const SIZE := 0.1       # metres, the longest side of a sample
const DISTANCE := 3.0   # metres in front of the camera, where a sample is drawn without `beside`

var count := 0
## Each sample is drawn here and out of reach of it: the kinds of lamps that reach a mesh shape its shader.
var beside: OmniLight3D
## A browser has the shaders ready from the list in its page (tools/web/shader_primer.js), but each one drawn here still
## makes a visit 10-20 ms longer. There what is at the van is drawn only where it will be, in the light of `beside` or not,
## and the headlamp with a shadow does not burn alone: what that leaves out comes into sight later, a few at a time.
var brief := OS.has_feature("web")
## Asked after the first picture, in a browser: whether its list helps. Without that each shader drawn here would take as
## long as at its first sight, and all of them together much longer than the start: then none is drawn.
var helped := Callable()
## Each opens a panel of the game, which is drawn under the cover once, one a frame: its letters nobody has drawn yet.
## Who runs this closes the last one.
var panels: Array[Callable] = []
var running := false # the cover is up and the tree is paused
var done := false
var draws := DisplayServer.get_name()!="headless" # no renderer: there is no frame to wait for
var frame_drawn: Signal = RenderingServer.frame_post_draw # a test without a renderer gives its own
var patience := 60.0 # seconds without a picture, then the game starts without the rest: see _process
var _idle := 0.0
var _made: Array[Node] = [] # the cover, the lamps and the samples of the run
var _former := [] # pause and process mode before it
var _samples: Array[Dictionary] = []
var _keys := {}
var _shaders := {}
var _lamps: Array[Light3D] = []
static var _flags := {} # class of a material -> the names of its flags and enums

## A phone keeps what it has compiled for its next start, a browser does so too more often than not. A PC would pay at each start
## and does not stop for long.
static func wanted(web := OS.has_feature("web")) -> bool:
    return web or MobileQuality.wanted()

## `mesh` should have the vertex format that the material will be drawn with. `lit`: in the light of `beside`, see `lights`.
func add(material: Material, mesh: Mesh = null, lit := true) -> void:
    _register(material,mesh,false,false,true,lit)

## Whether `beside` lights a node that stands next to it: on a phone it leaves out the course.
func lights(node: VisualInstance3D) -> bool:
    return not is_instance_valid(beside) or node.layers&beside.light_cull_mask!=0

## Registers what `root` and the nodes under it draw: meshes, MultiMeshes and particles.
func add_tree(root: Node) -> void:
    _walk(root,_register)

## Registers each kind of material under `root` once, whatever mesh wears it, hidden or not: for a whole world.
func add_kinds(root: Node) -> void:
    var shaders := {}
    var kinds := {}
    _walk(root,func(wears: Object, mesh: Mesh, instanced: bool, custom: bool, shadow: bool, _lit: bool) -> void:
        if not shaders.has(wears):
            shaders[wears] = _shader_of(wears)
        var kind := [shaders[wears],instanced]
        if not kinds.has(kind) or (shadow and not kinds[kind][4]): # a mesh with a shadow has one shader more
            kinds[kind] = [wears,mesh,instanced,custom,shadow,true])
    for sample: Array in kinds.values():
        _register.callv(sample+[true])

## Calls `found` for each material that `root` and the nodes under it draw, with the passes after it, and for the labels,
## which hide theirs. `unseen` gets the nodes whose shader this cannot tell, and why: tests/gfx_warmup.gd wants none.
func _walk(root: Node, found: Callable, unseen := func(_node: Node, _why: String) -> void: pass) -> void:
    var nodes := root.find_children("*","GeometryInstance3D",true,false)
    if root is GeometryInstance3D:
        nodes.append(root)
    for node: GeometryInstance3D in nodes:
        var shadow := node.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if node is Label3D:
            found.call(node,null,false,false,false,lights(node))
            continue
        var mesh: Mesh = null
        var instanced := node is MultiMeshInstance3D or node is CPUParticles3D
        if node is MeshInstance3D or node is CPUParticles3D:
            mesh = node.mesh
        elif node is MultiMeshInstance3D:
            mesh = node.multimesh.mesh if node.multimesh!=null else null
        else:
            unseen.call(node,"is a %s, which the walk does not know" % node.get_class())
            continue
        if mesh==null or mesh.get_surface_count()==0:
            unseen.call(node,"has no mesh yet")
            continue
        var custom: bool = node is CPUParticles3D or (node is MultiMeshInstance3D and node.multimesh.use_custom_data)
        for surface in mesh.get_surface_count():
            var material := node.material_override
            if material==null and node is MeshInstance3D:
                material = node.get_active_material(surface)
            if material==null:
                material = mesh.surface_get_material(surface)
            if material==null:
                unseen.call(node,"has no material on surface %d" % surface)
            while material!=null:
                found.call(material,mesh,instanced,custom,shadow,lights(node))
                material = material.next_pass
        var overlay := node.material_overlay
        while overlay!=null:
            found.call(overlay,mesh,instanced,false,false,lights(node))
            overlay = overlay.next_pass
    for tiles in root.find_children("*","GridMap",true,false):
        unseen.call(tiles,"is a GridMap, which the walk does not know")

## A light that will join the sun later: its copy lights the second pass.
func add_lamp(light: Light3D) -> void:
    _lamps.append(light)

## Of a material or a label. `instanced`: known as drawn one by one or many at once, which are two shaders; or in any way.
func has(wears: Object, instanced: Variant = null) -> bool:
    return wears!=null and _shaders.get(_shader_of(wears),[]).any(func(way: bool) -> bool: return instanced==null or way==instanced)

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
    _former = [get_tree().paused,process_mode]
    _idle = 0.0
    process_mode = Node.PROCESS_MODE_ALWAYS
    set_process(draws)
    _draw_to_the_end(camera)
    if running:
        await finished

## After a script error in `_draw` too: it returns at once to who waits for it.
func _draw_to_the_end(camera: Camera3D) -> void:
    await _draw(camera)
    _finish()

func _ready() -> void:
    set_process(running)

## Only during a run: a picture that never comes must not leave the cover and the pause for good. A weak phone needs long,
## but shows a picture from time to time. One frame counts for a second at most: it may have built shaders, or the browser
## had another page in front.
func _process(delta: float) -> void:
    _idle += minf(delta,1.0)
    if _idle>patience:
        push_warning("The shader warm-up has shown no picture for %.0f s: the game starts without the rest" % patience)
        _finish()

func _finish() -> void:
    if not running:
        return
    set_process(false)
    for node in _made:
        if is_instance_valid(node):
            node.free()
    _made.clear()
    get_tree().paused = _former[0]
    process_mode = _former[1]
    let_go()
    running = false
    done = true
    finished.emit()

## Drops the materials and meshes: after the run, or where there will be none. Otherwise what another
## profile has replaced would stay in memory. `count` and `has` still answer.
func let_go() -> void:
    _samples.clear()
    _keys.clear()

func _draw(camera: Camera3D) -> void:
    if draws:
        get_tree().paused = true # the van, the sounds and the controls wait
    _made.append(_make_cover())
    if helped.is_valid():
        if draws:
            await frame_drawn # the start view is drawn
        var helps: bool = running and await helped.call()
        if not running: # the picture or the answer has come too late
            return
        _idle = 0.0
        if not helps:
            _samples.clear()
            _lamps.clear()
            panels.clear()
    var lamps: Array[Light3D] = []
    for source in _lamps:
        var lamp := source.duplicate() as Light3D
        camera.add_child(lamp)
        _made.append(lamp)
        lamp.transform = Transform3D.IDENTITY
        lamps.append(lamp)
    var nodes: Array[GeometryInstance3D] = []
    var far: Array[GeometryInstance3D] = []
    for i in _samples.size():
        var sides: Array = [false] if not is_instance_valid(beside) else [_samples[i].lit] if brief and not _samples[i].world else [true,false]
        for near: bool in sides:
            var node := _make_sample(_samples[i],i%PER_FRAME)
            camera.add_child(node)
            _made.append(node)
            if near:
                node.global_position += beside.global_position-camera.to_global(Vector3(0,0,-DISTANCE))
            nodes.append(node)
            if not near:
                far.append(node)
    var nights: Array = [[],lamps]
    # A lamp with a shadow lights in a pass of its own, and some things are in the light of one lamp only.
    for shadow: bool in [true,false] if not brief else [false]:
        var some := lamps.filter(func(lamp: Light3D) -> bool: return lamp.shadow_enabled==shadow)
        if not some.is_empty() and some.size()<lamps.size():
            nights.append(some)
    # The world behind the cover is drawn too.
    for i in nights.size():
        for lamp in lamps:
            lamp.visible = lamp in nights[i]
        var shown := nodes if i<2 else far
        for first in range(0,maxi(shown.size(),1),PER_FRAME*2):
            var some := shown.slice(first,first+PER_FRAME*2)
            for node in some:
                node.visible = true
            if draws:
                await frame_drawn
                if not running: # the picture has come too late
                    return
                _idle = 0.0
            for node in some:
                node.visible = false
    for panel in panels:
        panel.call()
        if draws:
            await frame_drawn
            if not running:
                return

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
    var at := Vector3((slot%4-1.5)*SIZE*1.5,(floori(slot/4.0)-0.5)*SIZE*1.5,-DISTANCE)
    if sample.wears is Label3D:
        var label := sample.wears.duplicate(0) as Label3D
        label.text = "0"
        label.layers = 1 # one of the course has another, where `beside` does not reach on a phone
        label.transform = Transform3D(Basis.IDENTITY,at)
        label.visible = false
        return label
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
    node.material_override = sample.wears
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sample.shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var box := mesh.get_aabb()
    var shrink := SIZE/maxf(box.get_longest_axis_size(),0.001)
    node.transform = Transform3D(Basis.from_scale(Vector3.ONE*shrink),at-box.get_center()*shrink)
    node.visible = false
    return node

## `world`: a thing that need not be at the van.
func _register(wears: Object, mesh: Mesh, instanced: bool, custom: bool, shadow: bool, lit: bool, world := false) -> void:
    if wears==null:
        return
    var shader: Variant = _shader_of(wears)
    var ways: Array = _shaders.get_or_add(shader,[])
    if not instanced in ways:
        ways.append(instanced)
    var key := [shader,_format(mesh),instanced,custom,shadow,world and brief,lit or not brief]
    if _keys.has(key):
        return
    _keys[key] = true
    var used: Mesh = mesh
    if used==null:
        used = QuadMesh.new()
    _samples.append({"wears":wears,"mesh":used,"instanced":instanced,"custom":custom,"shadow":shadow,"lit":lit,"world":world})
    count += 1

## Materials with one shader compile once. A StandardMaterial3D builds its shader from its flags
## and enums; colours, numbers and textures are only the values that the shader reads.
## A shader goes by its id: the keys stay, and must not keep it in memory.
static func _shader_of(wears: Object) -> Variant:
    if wears is ShaderMaterial:
        return wears.shader.get_instance_id() if wears.shader!=null else 0
    if wears is Label3D: # the engine makes its material from these
        return str(["Label3D",wears.shaded,wears.double_sided,wears.no_depth_test,wears.fixed_size,wears.billboard,wears.alpha_cut,wears.alpha_antialiasing_mode])
    var kind := wears.get_class()
    if not _flags.has(kind): # from the class: an object hides the flags of a feature that is off, and may have metadata
        var names: Array[String] = []
        for property in ClassDB.class_get_property_list(kind):
            if property.usage&PROPERTY_USAGE_STORAGE and property.type in [TYPE_BOOL,TYPE_INT] and property.name!="render_priority":
                names.append(property.name)
        _flags[kind] = names
    return str([kind]+_flags[kind].map(wears.get))

static func _format(mesh: Mesh) -> Variant:
    if mesh is ArrayMesh:
        return mesh.surface_get_format(0)
    return "" if mesh==null else mesh.get_class()
