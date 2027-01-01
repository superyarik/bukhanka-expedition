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
static var longest_calm := 30.0 # seconds: a slow PC would go on for more than a minute, and graphics_guard.gd waits for the end
static var latest := 0 # when the last picture was made, in microseconds: graphics_guard.gd measures no computer beside it
static var draws := DisplayServer.get_name()!="headless" # nothing is drawn there; a test asks for it

## `settings` are [object, property, value] of the graphics to come, `scale` and `msaa` what their view has.
## With `sun`, for the lamps of a night, nobody waits for the end, and it goes calmly: one thing at a time, without the sun first and then with it,
## which is half of the new shaders each, and a rest after a costly one. It lasts for seconds, so it looks for its things
## anew all the time: who drives off takes the camera and the lamps along.
static func run(camera: Camera3D, settings: Array, scale: float, msaa: Viewport.MSAA, sun: DirectionalLight3D = null) -> void:
    if not draws:
        return
    var tree := camera.get_tree()
    for i in 600: # one at a time: the first to end takes LAYER off all lights
        if not camera.get_viewport().has_node("Rehearsal"):
            break
        give_way(camera.get_viewport())
        await tree.process_frame
        if not is_instance_valid(camera):
            return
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
    var known := {} # what a calm one has drawn
    if sun==null:
        var things := _in_sight(camera)
        for i in range(0,things.size(),HANDFUL):
            pictures.append([things.slice(i,i+HANDFUL),settings])
    var enough := ENOUGH_CALM if sun!=null else ENOUGH
    var until := Time.get_ticks_msec()+int(longest_calm*1000.0)
    while not pictures.is_empty() and is_instance_valid(camera) and not (sun!=null and (view.has_meta(&"wanted") or Time.get_ticks_msec()>until)):
        var start := Time.get_ticks_usec()
        eye.global_transform = camera.global_transform
        eye.force_update_transform() # or the pictures of the first frame would be taken from the middle of the world
        eye.set_perspective(camera.fov,camera.near,camera.far)
        while not pictures.is_empty() and Time.get_ticks_usec()-start<enough:
            var picture: Array = pictures.pop_front()
            _draw(view,picture[0],picture[1])
        latest = Time.get_ticks_usec()
        var took := latest-start
        if sun!=null and took>2*enough:
            await tree.create_timer(minf(took*REST/1e6,LONGEST_REST)).timeout
        await tree.process_frame
        if sun!=null and pictures.is_empty() and is_instance_valid(camera):
            pictures = _next(camera,settings,sun,known)
    for light: Variant in lights:
        if is_instance_valid(light):
            light.layers &= ~LAYER
    view.queue_free()

## To a calm one: other graphics come, and need other shaders. It ends before its next picture.
static func give_way(screen: Viewport) -> void:
    if screen.has_node("Rehearsal"):
        screen.get_node("Rehearsal").set_meta(&"wanted",true)

static func _in_sight(camera: Camera3D) -> Array[GeometryInstance3D]:
    var things: Array[GeometryInstance3D] = []
    for id in RenderingServer.instances_cull_convex(camera.get_frustum(),camera.get_world_3d().scenario):
        var thing := instance_from_id(id) as GeometryInstance3D
        if thing!=null and thing.is_visible_in_tree():
            things.append(thing)
    return things

## The pictures of the next few things in sight that are not in `known`. In the light of other lamps it is another thing.
## What has the most materials comes last, when the simple things have brought some of its shaders: it cannot be split.
static func _next(camera: Camera3D, settings: Array, sun: DirectionalLight3D, known: Dictionary) -> Array:
    var left: Array = [] # [number of materials, key, in the light of a lamp with a shadow, thing]
    for thing in _in_sight(camera):
        var box := thing.global_transform*thing.get_aabb()
        var lit := settings.map(func(s: Array) -> bool: return (s[0].global_transform*s[0].get_aabb()).intersects(box))
        var key := [thing.get_instance_id(),lit]
        if not known.has(key):
            left.append([thing.mesh.get_surface_count() if thing is MeshInstance3D and thing.mesh!=null else 1,key,
                range(lit.size()).any(func(i: int) -> bool: return lit[i] and settings[i][0].shadow_enabled),thing])
    left.sort_custom(func(a: Array, b: Array) -> bool: return a[0]<b[0])
    var pictures: Array = []
    for one: Array in left.slice(0,HANDFUL):
        known[one[1]] = true
        if one[2]: # without the sun, what no lamp with a shadow reaches would ask for a shader that it never has
            pictures.append([[one[3]],settings+[[sun,&"layers",0]]])
        pictures.append([[one[3]],settings])
    return pictures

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
