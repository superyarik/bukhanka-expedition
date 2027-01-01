extends SceneTree
## Run with --fixed-fps 120. The hidden pictures that make the shaders of the coming graphics and of the first night (graphics_rehearsal.gd): what
## is in each of them, one rehearsal at a time, and nothing of it left. Nothing is drawn here, only asked for.
const Rehearsal = preload("res://graphics_rehearsal.gd")
var failures := 0
var world := Node3D.new()
var camera := Camera3D.new()
var sun := DirectionalLight3D.new()
var lamp := SpotLight3D.new()
var things: Array[Node] = []
var pictures: Array = [] # [things, with the sun, with the lamp, frame]
var slow := false # a picture takes 20 ms

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ")+label)
    failures += int(not ok)

func seen(thing: VisualInstance3D) -> bool:
    return thing.layers&Rehearsal.LAYER!=0

func note() -> void:
    var some := things.filter(seen)
    if some.is_empty() and views()==0: return # a picture of the window
    pictures.append([some,seen(sun),lamp.visible,Engine.get_process_frames()])
    if slow: OS.delay_msec(20)

func views() -> int:
    return root.get_children().filter(func(node: Node) -> bool: return node is SubViewport and not node.is_queued_for_deletion()).size()

func rehearse(ended: Array, title: String, gentle: bool) -> void:
    await Rehearsal.run(camera,[[lamp,&"visible",true]],1.0,Viewport.MSAA_DISABLED,sun if gentle else null)
    ended.append(title)

func clean() -> bool:
    return views()==0 and not lamp.visible and sun.layers==1 and lamp.layers==1 and things.all(func(thing: Node) -> bool: return thing.layers==1)

func _run() -> void:
    Rehearsal.draws = true
    root.add_child(world)
    for node: Node in [camera,sun,lamp]:
        world.add_child(node)
    lamp.visible = false
    lamp.shadow_enabled = true
    lamp.spot_range = 20.0
    lamp.spot_angle = 10.0
    for i in 7: # the last one stands out of its light
        var box := MeshInstance3D.new()
        box.mesh = BoxMesh.new()
        box.custom_aabb = AABB(-Vector3.ONE*0.5,Vector3.ONE) # without a renderer a mesh has none, and would be out of view
        box.position = Vector3(i-3.0 if i<6 else 5.0,0,-8)
        world.add_child(box)
        things.append(box)
    await process_frame
    await process_frame
    RenderingServer.frame_pre_draw.connect(note)
    var drawn := func() -> Array: return pictures.filter(func(p: Array) -> bool: return not p[0].is_empty())

    var ended := []
    await rehearse(ended,"change",false)
    var all: Array = drawn.call()
    check(all.map(func(p: Array) -> int: return p[0].size())==[3,3,1] and all.all(func(p: Array) -> bool: return p[1] and p[2]),"new graphics: a few things at a time, with the sun and the coming lamp: %s" % [all.map(func(p: Array) -> Array: return [p[0].size(),p[1],p[2]])])
    await process_frame
    check(clean(),"and nothing of it is left")

    pictures.clear()
    await rehearse(ended,"night",true)
    all = drawn.call()
    var last := things[6]
    check(all.size()==2*6+1 and all.all(func(p: Array) -> bool: return p[0].size()==1 and p[2]),"the night: one thing at a time, %d pictures" % all.size())
    check(things.all(func(thing: Node) -> bool: return all.filter(func(p: Array) -> bool: return thing in p[0]).map(func(p: Array) -> bool: return p[1])==([true] if thing==last else [false,true])),
        "what the lamp reaches in two parts, without the sun and with it, the rest at once")
    await process_frame
    check(clean(),"and nothing of it is left")

    pictures.clear()
    slow = true
    await rehearse(ended,"night",true)
    slow = false
    var gaps := []
    for i in range(1,pictures.size()):
        gaps.append(pictures[i][3]-pictures[i-1][3])
    check(gaps.size()==13 and gaps.min()>=floori(0.02*Rehearsal.REST*120),"a costly picture has a rest after it: %s frames" % [gaps])
    await process_frame

    # Other graphics while the hidden night is still at work.
    pictures.clear()
    ended.clear()
    slow = true
    rehearse(ended,"night",true)
    await process_frame
    rehearse(ended,"change",false)
    rehearse(ended,"change",false)
    var most := 0
    var unlit := 0
    for i in 2000:
        most = maxi(most,views())
        unlit += int(views()>0 and not seen(lamp))
        if ended.size()==3: break
        await process_frame
    slow = false
    await process_frame
    check(most==1 and unlit==0,"one at a time: %d at once, %d frames without the light of the lamps" % [most,unlit])
    check(ended==["night","change","change"] and clean(),"the second waits for the first, and nothing is left: %s" % [ended])
    all = drawn.call()
    check(all.filter(func(p: Array) -> bool: return p[0].size()==1).size()<=4+2 and all.filter(func(p: Array) -> bool: return p[0].size()==3).size()==4,
        "the night gives way: other graphics need other shaders: %s" % [all.map(func(p: Array) -> int: return p[0].size())])
    world.queue_free()
    await process_frame
    print("GFX_REHEARSAL failures=",failures)
    quit(int(failures>0))
