extends SceneTree
## Windowed check of the lamp halos, pixel by pixel; run it after any change to lights or halos:
## HOME=$(mktemp -d) godot --path . --resolution 320x180 --script res://tools/halo_probe.gd -- --part=road [--out=<dir for pictures>]
## Parts, one run each (under a minute): road, ramp, snow, vehicles (trailer, 8x8, flight).
## The window takes no focus and sits in a screen corner; the frames come from a 960x540 SubViewport.
## Each halo is shown and hidden in a paused world, in the worst draw order: an opaque box with a
## second light pass last, then this halo first of the transparent things. It must add nothing at the
## corners of its square, and the same amount in the middle at every heading of the vehicle.
var lab: Node3D
var cam := Camera3D.new()
var box := MeshInstance3D.new()
var omni := OmniLight3D.new()
var seen := {} # "case node" -> [dimmest middle, brightest middle, worst corner]
var out := ""
var part := ""
var view := SubViewport.new()

func _initialize() -> void:
    DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
    DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
    var screen := DisplayServer.screen_get_usable_rect()
    DisplayServer.window_set_position(screen.end-DisplayServer.window_get_size())
    create_timer(75.0).timeout.connect(quit.bind(3)) # never leave a window behind
    _run.call_deferred()

func _grab() -> Image:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    return view.get_texture().get_image()

## Every halo of `skin`, seen from behind it (a head lamp: from in front), standing on `body`.
func _look(label: String, body: Node3D, skin: Node3D, far: float, degrees: int) -> void:
    paused = true
    lab.lamps.advance(0.0,1.0,true,true,0.0) # tail, stop, reverse and head lamps together
    if body != lab.car:
        lab.trailer_rig.trailer_lamps[body].mirror(lab.lamps)
    lab.halos.update(1.0)
    var mine: Array = lab.halos.entries.filter(func(e: Dictionary) -> bool: return e.root == skin)
    for e: Dictionary in lab.halos.entries:
        e.material.render_priority = -128
        for n: MeshInstance3D in e.nodes:
            n.visible = false
    for front: bool in [false,true]:
        var here := body.global_transform
        # A vehicle looks to -Z; a trailer's rear, where all its lamps are, is its -Z.
        cam.global_position = here*Vector3(0.0,1.6,(-far if front else far)*(1.0 if body == lab.car else -1.0))
        cam.look_at(here.origin+Vector3.UP*0.8)
        var shown: Array[MeshInstance3D] = []
        for e: Dictionary in mine:
            if (e.id == "head") != front:
                continue
            for i in e.nodes.size():
                var node: MeshInstance3D = e.nodes[i]
                # A tree or a rock between the camera and the lamp is cut away by the near plane.
                cam.near = maxf(-cam.to_local(node.global_position).z-0.45,0.05)
                box.global_position = cam.global_transform*(Vector3(-0.48,0.28,-1.0)*(cam.near+0.3))
                omni.global_position = box.global_position+Vector3.UP*0.1
                var off: Image = await _grab()
                node.visible = true
                var on: Image = await _grab()
                node.visible = false
                shown.append(node)
                var centre := node.global_position
                centre += (cam.global_position-centre).normalized()*0.2
                var scale: float = e.material.get_shader_parameter("size")
                var screen := func(x: float, y: float) -> Vector2i:
                    return Vector2i(cam.unproject_position(centre+(cam.global_basis.x*x+cam.global_basis.y*y)*scale))
                var add := func(at: Vector2i) -> float:
                    var d := on.get_pixelv(at)-off.get_pixelv(at)
                    return maxf(maxf(d.r,d.g),d.b)*255.0
                var corner := 0.0
                for way: Vector2 in [Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
                    corner = maxf(corner,add.call(screen.call(way.x*0.47,way.y*0.47)))
                # The middle, as the strength the halo would have at its very centre: every pixel of a
                # disc divided by the fall-off there. Pixels that reach full red are left out: the
                # lamp's own glass leaves no room there, and how much it takes depends on the moon.
                var at := cam.unproject_position(centre)
                var half := at.distance_to(cam.unproject_position(centre+cam.global_basis.x*0.5*scale))
                var middle := 0.0
                var lit := 0
                for x in range(floori(at.x-0.4*half),ceili(at.x+0.4*half)+1):
                    for y in range(floori(at.y-0.4*half),ceili(at.y+0.4*half)+1):
                        var away := 1.0-Vector2(x+0.5,y+0.5).distance_to(at)/half
                        if away >= 0.6 and on.get_pixel(x,y).r < 0.99:
                            middle += add.call(Vector2i(x,y))/(away*away)
                            lit += 1
                var key := "%s %s%d" % [label,e.id,i]
                var was: Array = seen.get(key,[INF,-INF,0.0])
                if lit > 0: # a square halo can fill the whole disc with full red; its corners still count
                    was[0] = minf(was[0],middle/lit)
                    was[1] = maxf(was[1],middle/lit)
                seen[key] = [was[0],was[1],maxf(was[2],corner)]
        if out != "" and not shown.is_empty():
            cam.near = 0.05
            for node in shown:
                node.visible = true
            (await _grab()).save_jpg(out.path_join("%s_%s_%03d.jpg" % [label,"front" if front else "rear",degrees]),0.92)
            for node in shown:
                node.visible = false
    paused = false

func _park(body: Node3D, at: Vector2, degrees: int, lift: float) -> void:
    var place := Vector3(at.x,lab.course.sample(at.x,at.y)+lift,at.y)
    if body == lab.car:
        lab._teleport(place,deg_to_rad(degrees))
    else:
        body.global_transform = Transform3D(Basis(Vector3.UP,deg_to_rad(degrees)),place)
    await create_timer(0.6).timeout

func _run() -> void:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--out="):
            out = arg.trim_prefix("--out=")
        if arg.begins_with("--part="):
            part = arg.trim_prefix("--part=")
    var places := {"road":Vector2(0,120),"ramp":Vector2(7.4,-14),"snow":Vector2(-60,60)}
    if not part in places and part != "vehicles":
        push_error("--part=road|ramp|snow|vehicles")
        quit(2)
        return
    if out != "":
        DirAccess.make_dir_recursive_absolute(out)
    view.size = Vector2i(960,540)
    view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    view.msaa_3d = root.msaa_3d
    view.positional_shadow_atlas_size = root.positional_shadow_atlas_size
    for i in 4:
        view.set_positional_shadow_atlas_quadrant_subdiv(i,root.get_positional_shadow_atlas_quadrant_subdiv(i))
    root.add_child(view)
    root.disable_3d = true
    lab = load("res://lab.tscn").instantiate()
    root.add_child(lab)
    current_scene = lab
    view.world_3d = root.find_world_3d()
    await create_timer(2.0).timeout
    for layer in lab.find_children("*","CanvasLayer",true,false):
        layer.visible = false
    box.mesh = BoxMesh.new()
    box.scale = Vector3.ONE*0.05
    box.material_override = StandardMaterial3D.new()
    box.material_override.render_priority = 127
    omni.shadow_enabled = true
    omni.omni_range = 0.6
    root.add_child(box)
    root.add_child(omni)
    view.add_child(cam)
    cam.make_current()
    lab.day_night.toggle()
    if part == "snow":
        lab.winter.toggle()
        lab.winter.snow.visible = false
    await create_timer(2.0).timeout
    if part in places:
        for degrees in range(0,360,15):
            await _park(lab.car,places[part],degrees,0.7)
            await _look(part,lab.car,lab.body_art,4.5,degrees)
    else:
        var trailer: RigidBody3D = lab.trailer_rig.trailers[0]
        var ride: float = trailer.global_position.y-lab.course.sample(trailer.global_position.x,trailer.global_position.z)
        var home := trailer.global_transform
        await _park(lab.car,Vector2(12,120),0,0.7)
        for degrees in range(0,360,45):
            await _park(trailer,Vector2(0,120),degrees,ride)
            await _look("trailer",trailer,trailer,4.5,degrees)
        trailer.global_transform = home # out of the way of the 8x8
        for variant in 2:
            lab._set_eight_variant(variant)
            for degrees in range(0,360,45):
                await _park(lab.car,Vector2(0,120),degrees,1.0)
                await _look("8x8_%d" % variant,lab.car,lab.big_body_art[variant],6.5,degrees)
        lab._set_eight_variant(-1)
        await _park(lab.car,Vector2(8,-5),0,0.7)
        lab.flight.start()
        await create_timer(5.0).timeout
        await _look("flight",lab.car,lab.body_art,4.5,0)
    # A halo that was never looked at must not pass: seven on the van, twenty-two on the other vehicles.
    var expected := 22 if part == "vehicles" else 7
    var failures := int(seen.size() != expected)
    if failures:
        print("HALO FAIL: %d checks, expected %d" % [seen.size(),expected])
    for key: String in seen:
        var s: Array = seen[key]
        var bad: bool = s[2] > 2.0 or s[0] == INF or s[0] < 8.0 or s[1]-s[0] > 0.1*s[1]
        failures += int(bad)
        print("HALO %-18s middle %5.1f..%5.1f corner %5.1f%s" % [key,s[0],s[1],s[2],"  FAIL" if bad else ""])
    print("HALO_PROBE checks=%d failures=%d" % [seen.size(),failures])
    quit(1 if failures else 0)
