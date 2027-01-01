extends RefCounted
## With other splits of the sun, another 3D scale or lamps without a shadow the engine makes another shader of
## every material in sight. Left to the picture that first needs them, they hold it for a second and more. Here
## they are drawn before that, a few things of the view at a time, into a picture of a few pixels that nobody
## sees: until all are done the game keeps its former settings and goes on. What has been drawn once is never
## made again. What lies behind the camera is left to the moment when it comes into sight.
## The night is drawn so as well, once at each start of a PC (lab._rehearse_night), or the first L would hold the picture.
const LAYER := 1<<30    # no camera of the game draws it
const WIDTH := 64       # pixels
const HANDFUL := 3      # things of one such picture: each may bring several shaders
const ENOUGH := 20000   # microseconds of a frame, and then the picture that has begun
const ENOUGH_CALM := 4000
const REST := 6         # times as long as a costly picture took, before the next one
const LONGEST_REST := 0.3
static var draws := DisplayServer.get_name()!="headless" # nothing is drawn there; a test asks for it

## `settings` are [object, property, value] of the graphics to come, `scale` and `msaa` what their view has.
## With `sun` nobody waits for the end, and it goes calmly: one thing at a time, without the sun first and then with it,
## which is half of the new shaders each, and a rest after a costly one.
static func run(camera: Camera3D, settings: Array, scale: float, msaa: Viewport.MSAA, sun: DirectionalLight3D = null) -> void:
    if not draws:
        return
    var tree := camera.get_tree()
    # One at a time: the first to end takes LAYER off all lights. A calm one gives way, its shaders are for the former graphics.
    for i in 600:
        var other := camera.get_viewport().get_node_or_null("Rehearsal")
        if other==null:
            break
        other.set_meta(&"wanted",true)
        await tree.process_frame
        if not is_instance_valid(camera):
            return
    var things: Array[GeometryInstance3D] = []
    for id in RenderingServer.instances_cull_convex(camera.get_frustum(),camera.get_world_3d().scenario):
        var thing := instance_from_id(id) as GeometryInstance3D
        if thing!=null and thing.is_visible_in_tree():
            things.append(thing)
    var view := SubViewport.new()
    view.name = "Rehearsal"
    var whole := camera.get_viewport().get_visible_rect().size
    view.size = Vector2i(WIDTH,maxi(int(WIDTH*whole.y/whole.x),1))
    view.render_target_update_mode = SubViewport.UPDATE_DISABLED
    view.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
    view.scaling_3d_scale = scale
    view.msaa_3d = msaa
    var eye := Camera3D.new()
    eye.cull_mask = LAYER
    view.add_child(eye)
    camera.get_viewport().add_child(view)
    # A camera lights nothing with the lamps of other layers, and their number makes the shader too.
    var lights := tree.root.find_children("*","Light3D",true,false)
    for light: Light3D in lights:
        light.layers |= LAYER
    var pictures: Array = [[[],settings]] # [things, settings]; the first has only the sky
    if sun==null:
        for i in range(0,things.size(),HANDFUL):
            pictures.append([things.slice(i,i+HANDFUL),settings])
    else:
        var alone := settings+[[sun,&"layers",0]]
        for thing in things:
            # Without the sun, what no lamp with a shadow reaches would ask for a shader that it never has.
            var box := thing.global_transform*thing.get_aabb()
            if settings.any(func(s: Array) -> bool: return s[0].shadow_enabled and (s[0].global_transform*s[0].get_aabb()).intersects(box)):
                pictures.append([[thing],alone])
            pictures.append([[thing],settings])
    var enough := ENOUGH_CALM if sun!=null else ENOUGH
    while not pictures.is_empty() and is_instance_valid(camera) and not (sun!=null and view.has_meta(&"wanted")):
        var start := Time.get_ticks_usec()
        eye.global_transform = camera.global_transform
        eye.force_update_transform() # or the pictures of the first frame would be taken from the middle of the world
        eye.set_perspective(camera.fov,camera.near,camera.far)
        while not pictures.is_empty() and Time.get_ticks_usec()-start<enough:
            var picture: Array = pictures.pop_front()
            _draw(view,picture[0],picture[1])
        var took := Time.get_ticks_usec()-start
        if sun!=null and took>2*enough:
            await tree.create_timer(minf(took*REST/1e6,LONGEST_REST)).timeout
        await tree.process_frame
    for light: Variant in lights:
        if is_instance_valid(light):
            light.layers &= ~LAYER
    view.queue_free()

static func _draw(view: SubViewport, things: Array, settings: Array) -> void:
    var layers: Array[int] = []
    for thing: Variant in things:
        layers.append(thing.layers if is_instance_valid(thing) else 0)
        if is_instance_valid(thing):
            thing.layers |= LAYER
    var former: Array = []
    for s: Array in settings:
        former.append((s[0] as Object).get(s[1]))
        (s[0] as Object).set(s[1],s[2])
    var screen := view.get_parent().get_viewport().get_viewport_rid()
    var mode := RenderingServer.viewport_get_update_mode(screen)
    RenderingServer.viewport_set_update_mode(screen,RenderingServer.VIEWPORT_UPDATE_DISABLED)
    view.render_target_update_mode = SubViewport.UPDATE_ONCE
    RenderingServer.force_draw(false)
    RenderingServer.viewport_set_update_mode(screen,mode)
    for i in settings.size():
        (settings[i][0] as Object).set(settings[i][1],former[i])
    for i in things.size():
        if is_instance_valid(things[i]):
            things[i].layers = layers[i]
