extends RefCounted
## With other splits of the sun, another 3D scale or lamps without a shadow the engine makes another shader of
## every material in sight. Left to the picture that first needs them, they hold it for a second and more. Here
## they are drawn before that, a few things of the view at a time, into a picture of a few pixels that nobody
## sees: until all are done the game keeps its former settings and goes on. What has been drawn once is never
## made again. What lies behind the camera is left to the moment when it comes into sight.
const LAYER := 1<<30    # no camera of the game draws it
const WIDTH := 64       # pixels
const HANDFUL := 3      # things of one such picture: each may bring several shaders
const ENOUGH := 20000   # microseconds of a frame, and then the picture that has begun

## `settings` are [object, property, value] of the graphics to come, `scale` and `msaa` what their view has.
static func run(camera: Camera3D, settings: Array, scale: float, msaa: Viewport.MSAA) -> void:
    if DisplayServer.get_name()=="headless": # nothing is drawn there
        return
    var tree := camera.get_tree()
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
    var next := -HANDFUL # the first picture has only the sky
    while next<things.size() and is_instance_valid(camera):
        var start := Time.get_ticks_usec()
        eye.global_transform = camera.global_transform
        eye.set_perspective(camera.fov,camera.near,camera.far)
        while next<things.size() and Time.get_ticks_usec()-start<ENOUGH:
            _draw(view,things.slice(next,next+HANDFUL) if next>=0 else [],settings)
            next += HANDFUL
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
