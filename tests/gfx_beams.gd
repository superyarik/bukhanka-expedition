extends SceneTree
## The light of the headlamps and the front fog lamps seen in the air (light_beams.gd), on a PC only: when it shows,
## where it stands, how long it is, from where it is seen; and that a phone and a browser get nothing of it.
## Headless draws nothing: how it looks is for the eye. Run plain, with -- --mobile-quality, with
## -- --gfx-profile=ultra and with -- --gfx-disable=beams. Run with --fixed-fps 120.
const GraphicsProfile = preload("res://graphics_profile.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const EightArt = preload("res://eight_by_eight_art.gd")
const BEAMS := "res://light_beams.gd" # loaded, so that the test still runs where there is none
const SHADER := "res://light_beam.gdshader"
const STEP := 1.0/60.0
const PAIRS := ["head","fog"]

var failures := 0
var game: Node3D
var fx: Node3D # null on a phone and with --gfx-disable=beams
var side := Vector3.ZERO # an eye beside the van, from where the beams are seen best

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func _run() -> void:
    profiles()
    var cached := ResourceLoader.has_cached(SHADER)
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    await ticks(60)
    fx = game.get("light_beams")
    switches(cached)
    if fx!=null:
        made_of_little()
        shader_rules()
        first_picture()
        await follows_the_keys()
        # From here on the test calls the lamps and the beams itself.
        game.set_process(false)
        game.set_physics_process(false)
        await ground_under_the_wheels()
        game.car.freeze = true
        game.car.global_transform = Transform3D(Basis.IDENTITY,Vector3(0,200,0)) # nothing in reach
        await ticks(2)
        when_they_show()
        stronger_in_snow_and_mist()
        at_the_lamps_of_each_van()
        lamps_follow_tilt()
        seen_from()
        await length_by_the_obstacle()
        await weaker_under_a_roof()
        await no_flash_after_a_pause()
        rays_are_few()
        await nothing_old_after_a_jump()
        await twenty_rounds()
    print("GFX_BEAMS failures=",failures)
    quit(1 if failures else 0)

func profiles() -> void:
    for asked: StringName in [&"auto",&"mobile",&"balanced",&"ultra"]:
        for handheld: bool in [false,true]:
            for web: bool in [false,true]:
                var profile := GraphicsProfile.resolve(asked,handheld,web)
                check(profile.get("beams")==(profile.id!=&"mobile" and not handheld and not web),"profiles: %s%s%s, beams %s" % [asked,", a phone" if handheld else "",", a browser" if web else "",profile.get("beams")])

## A phone and a browser: no node, no material, no ray. The only thing that makes them is the value of the profile.
func switches(cached: bool) -> void:
    var wanted := not MobileQuality.wanted() and not GraphicsProfile.disabled("beams")
    check((fx!=null)==wanted,"switches: the beams are %s" % ("there" if wanted else "not there"))
    var drawn := game.find_children("*","GeometryInstance3D",true,false).filter(func(node: GeometryInstance3D) -> bool:
        var material := node.material_override as ShaderMaterial
        return material!=null and material.shader!=null and material.shader.resource_path==SHADER)
    check((drawn.size()>0)==wanted,"switches: %d meshes have their shader" % drawn.size())
    check(not cached and ResourceLoader.has_cached(SHADER)==wanted,"switches: their shader is %s" % ("loaded" if wanted else "not even loaded"))
    var of_script := game.find_children("*","Node3D",true,false).filter(func(node: Node) -> bool:
        return node.get_script()!=null and node.get_script().resource_path==BEAMS)
    check(of_script.size()==int(wanted),"switches: %d nodes that could cast a ray for them" % of_script.size())
    for id: StringName in [&"auto",&"mobile",&"balanced",&"ultra"]:
        check(ResourceLoader.exists(BEAMS) and not load(BEAMS).wanted(GraphicsProfile.resolve(id,false,true)),"switches: a browser that asks for %s makes none" % id)

func cones(id: String) -> Array:
    return fx.pairs[id].nodes

func made_of_little() -> void:
    var nodes := cones("head")+cones("fog")
    check(nodes.size()==4 and fx.get_child_count()==4,"made_of_little: one cone for each lamp, 4 draw calls at most")
    var materials := {}
    var meshes := {}
    for node: MeshInstance3D in nodes:
        materials[node.material_override] = true
        meshes[node.mesh] = true
        check(node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"made_of_little: %s casts no shadow" % node.name)
    check(materials.size()==2 and meshes.size()==1,"made_of_little: a material for each pair, one mesh")
    var triangles: int = nodes[0].mesh.get_faces().size()/3
    check(triangles<=100,"made_of_little: %d triangles in a cone" % triangles)
    check(fx.find_children("*","Light3D",true,false).is_empty(),"made_of_little: no light of their own")
    check(fx.get_parent()==game.lamps,"made_of_little: they ride with the lamps")

func shader_rules() -> void:
    var code: String = load(SHADER).code
    var modes := code.substr(code.find("render_mode"),code.find(";",code.find("render_mode"))-code.find("render_mode"))
    for mode: String in ["unshaded","blend_add","depth_draw_never","shadows_disabled","fog_disabled"]:
        check(mode in modes,"shader_rules: "+mode)
    check(not "depth_test_disabled" in modes,"shader_rules: the depth test stays on")
    for word: String in ["SCREEN_TEXTURE","hint_screen_texture","hint_depth_texture","DEPTH_TEXTURE"]:
        check(not word in code,"shader_rules: no "+word)
    var plain := RegEx.create_from_string("//[^\\n]*").sub(code,"",true)
    check(not "ALPHA" in plain and "ALBEDO" in plain,"shader_rules: the fall-off is in ALBEDO, ALPHA is not written")

## Without a renderer there is no picture and so no first one; what is left behind is asked for in a window.
func first_picture() -> void:
    check(game.find_child("FirstDraw",true,false)==null,"first_picture: nothing is left of the first draw")
    check(fx.strength("head")==0.0 and not cones("head")[0].visible and not cones("fog")[0].visible,"first_picture: by day nothing shows")

func key(c: Key) -> void:
    for pressed: bool in [true,false]:
        var e := InputEventKey.new()
        e.physical_keycode = c
        e.pressed = pressed
        Input.parse_input_event(e)
        await ticks(5)

## In the game, with its own keys and its own clock.
func follows_the_keys() -> void:
    await key(KEY_L)
    await ticks(150)
    check(cones("head").all(func(n: Node3D) -> bool: return n.is_visible_in_tree()) and not cones("fog")[0].visible,"follows_the_keys: night, Q is on and O is off")
    await key(KEY_O)
    check(cones("fog").all(func(n: Node3D) -> bool: return n.is_visible_in_tree()),"follows_the_keys: O shows the fog lamps")
    await key(KEY_Q)
    check(not cones("head")[0].visible and cones("fog")[0].visible,"follows_the_keys: Q hides the headlamps alone")
    await key(KEY_Q)
    await key(KEY_O)
    await key(KEY_L)
    await ticks(150)
    check(not cones("head")[0].visible,"follows_the_keys: day again")

func set_lamps(head: bool, fog: bool, night: float, snow := 0.0) -> void:
    game.lamps.set_headlights(head)
    game.lamps.set_fog(fog)
    game.lamps.advance(0.0,night,false,false,0.0)
    fx.update(STEP,night,snow,side)

## A few seconds of the beams alone, until the lengths have come to rest.
func rest(night := 1.0, snow := 0.0) -> void:
    for i in 240:
        fx.update(STEP,night,snow,side)

func aside() -> Vector3:
    return game.lamps.to_global(Vector3(9,1.5,-6))

func ground_under_the_wheels() -> void:
    side = aside()
    set_lamps(true,true,1.0)
    rest()
    var wheel: Node3D = game.car.wheel_array[0]
    var deep: float = -game.lamps.to_local(wheel.get_collision_point()).y
    check(wheel.is_colliding() and absf(fx.ground-deep)<0.05,"ground_under_the_wheels: %.2f m under the car, %.2f m by the beams" % [deep,fx.ground])
    game.lamps.set_airborne(true)
    rest()
    check(fx.ground>20.0,"ground_under_the_wheels: none in flight")
    game.lamps.set_airborne(false)
    rest()
    var home: Transform3D = game.car.global_transform
    game.car.freeze = true
    game.car.global_position += Vector3.UP*3.0
    await ticks(3)
    for i in 30:
        fx.update(STEP,1.0,0.0,side)
    check(fx.ground>deep+0.5,"ground_under_the_wheels: in a jump on the wheels it falls away: %.2f m" % fx.ground)
    game.car.global_transform = home

func when_they_show() -> void:
    side = aside()
    var seen := func() -> Array: return PAIRS.map(func(id: String) -> bool: return cones(id)[0].visible and cones(id)[1].visible and fx.strength(id)>0.0)
    for state: Array in [
        ["a clear day",true,true,0.0,0.0,[false,false]],
        ["dusk",true,true,0.5,0.0,[true,true]],
        ["night",true,true,1.0,0.0,[true,true]],
        ["night, only Q",true,false,1.0,0.0,[true,false]],
        ["night, only O",false,true,1.0,0.0,[false,true]],
        ["night, no lamps",false,false,1.0,0.0,[false,false]],
        ["a blizzard by day",true,true,0.0,1.0,[true,true]],
        ["a blizzard by day, no lamps",false,false,0.0,1.0,[false,false]],
        ["a blizzard at night",true,true,1.0,1.0,[true,true]]]:
        set_lamps(state[1],state[2],state[3],state[4])
        check(seen.call()==state[5],"when_they_show: %s: %s" % [state[0],seen.call()])
    for night: float in [0.0008,0.0]: # the night ends: what is left of a beam is too little to tell from none
        set_lamps(true,true,night)
    check(seen.call()==[false,false] and not cones("head")[0].visible,"when_they_show: nothing stays behind in the morning")
    # The fog lamps light nothing in the air (vehicle_lamps.gd), so nothing of them is seen there.
    game.lamps.set_airborne(true)
    set_lamps(true,true,1.0)
    check(seen.call()==[true,false],"when_they_show: in flight the headlamps alone")
    game.lamps.set_airborne(false)

func stronger_in_snow_and_mist() -> void:
    var env: Environment = game.day_night.env
    for id: String in PAIRS:
        set_lamps(true,true,1.0)
        var clear: float = fx.strength(id)
        set_lamps(true,true,1.0,0.5)
        var flurry: float = fx.strength(id)
        set_lamps(true,true,1.0,1.0)
        var blizzard: float = fx.strength(id)
        check(clear>0.0 and flurry>clear*1.2 and blizzard>clear*2.0,"stronger_in_snow_and_mist: %s: clear %.3f, snow %.3f, blizzard %.3f" % [id,clear,flurry,blizzard])
        set_lamps(true,true,0.25)
        check(fx.strength(id)<clear,"stronger_in_snow_and_mist: %s: less at dusk" % id)
        # The low haze over the water is the height fog of the engine.
        env.fog_height = game.lamps.global_position.y+1.0
        env.fog_height_density = 0.3
        set_lamps(true,true,1.0)
        var mist: float = fx.strength(id)
        env.fog_height = game.lamps.global_position.y-3.0
        set_lamps(true,true,1.0)
        check(mist>clear*1.2 and is_equal_approx(fx.strength(id),clear),"stronger_in_snow_and_mist: %s: %.3f in the haze, not over it" % [id,mist])
        env.fog_height = 0.0
        env.fog_height_density = 0.0

## The middle of every piece of glass that burns with the headlamps, on the skin that is seen.
func glass_points(skin: Node3D) -> PackedVector3Array:
    var points := PackedVector3Array()
    for part: MeshInstance3D in skin.find_children("*","MeshInstance3D",true,false):
        for surface in part.mesh.get_surface_count():
            if part.get_active_material(surface) in game.lamps.groups["head"]:
                points.append_array(game.lamps.global_transform.affine_inverse()*part.global_transform*part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
    return points

func at_the_lamps_of_each_van() -> void:
    for variant: int in [-1,0,1,-1]:
        game._set_eight_variant(variant)
        set_lamps(true,true,1.0)
        var mounts := EightArt.lamp_mounts(variant)
        var skin: Node3D = game.body_art if variant<0 else game.big_body_art[variant]
        for i in 2:
            var head: Node3D = cones("head")[i]
            var fog: Node3D = cones("fog")[i]
            check(head.position.distance_to(mounts.head[i])<0.001 and fog.position.distance_to(mounts.fog[i])<0.06,"at_the_lamps_of_each_van: %d: lamp %d has its cones" % [variant,i])
            check(head.transform.is_equal_approx(game.lamps.beams[i].transform) and fog.transform.is_equal_approx(game.lamps.fog_beams[i].transform),"at_the_lamps_of_each_van: %d: they look where the light falls" % variant)
            var near := INF
            for p in glass_points(skin):
                near = minf(near,absf(p.z-head.position.z)+maxf(Vector2(p.x-head.position.x,p.y-head.position.y).length()-0.12,0.0))
            check(near<0.03,"at_the_lamps_of_each_van: %d: %.0f mm from the glass" % [variant,near*1000.0])
            var lens: Node3D = game.lamps.fog_front_lenses[i]
            check(lens.get_parent()==skin and lens.global_position.distance_to(fog.global_position)<0.06,"at_the_lamps_of_each_van: %d: the fog lamp has its own" % variant)

func lamps_follow_tilt() -> void:
    set_lamps(true,true,1.0)
    var pairs := [[cones("head"),game.lamps.beams],[cones("fog"),game.lamps.fog_beams]]
    var level: Vector3 = cones("head")[0].global_basis.z
    var turned := func(label: String) -> void:
        set_lamps(true,true,1.0)
        check(cones("head")[0].global_basis.z.angle_to(level)>0.2,"lamps_follow_tilt: %s: the beam has turned" % label)
        for pair: Array in pairs:
            for i in 2:
                check(pair[0][i].global_transform.is_equal_approx(pair[1][i].global_transform),"lamps_follow_tilt: %s: %s lies in its light" % [label,pair[0][i].name])
    game.car.global_transform = Transform3D(Basis.from_euler(Vector3(0.1,0.7,0.3)),Vector3(0,200,0))
    turned.call("the car rolls")
    # As lab.gd does it each frame in the air.
    game.lamps.transform = Transform3D(Basis.from_euler(Vector3(-0.5,0.2,0.9)),Vector3(0.1,0.3,0.0))
    turned.call("the van tumbles in the air")
    game.lamps.transform = Transform3D.IDENTITY
    game.car.global_transform = Transform3D(Basis.IDENTITY,Vector3(0,200,0))

## The eye decides: nothing along the beam, so that no glass and no road is veiled, and nothing inside it.
func seen_from() -> void:
    set_lamps(true,true,1.0)
    var share := func(at: Vector3, snow := 0.0) -> Array:
        fx.update(STEP,1.0,snow,game.lamps.to_global(at))
        return PAIRS.map(func(id: String) -> float: return fx.strength(id)/fx.full(1.0,snow))
    var beside: Array = share.call(Vector3(9,1.5,-6))
    check(beside.min()>0.9,"seen_from: the side: %s" % [beside])
    # In the cabin and on the bonnet: not one cone is drawn over the glass.
    for seat: Array in [["the seat of the driver",Vector3(-0.48,1.35,-1.235)],["the camera that looks back",Vector3(0.09,1.395,-0.73)],["the camera on the bonnet",Vector3(0,1.53,-2.27)]]:
        for snow: float in [0.0,1.0]:
            var inside_van: Array = share.call(seat[1],snow)
            check(inside_van==[0.0,0.0] and not cones("head")[0].visible and not cones("fog")[0].visible,"seen_from: %s, snow %.0f: %s" % [seat[0],snow,inside_van])
    var chase: Array = share.call(Vector3(0,3.7,7.45))
    check(chase.max()<0.6 and chase.min()>0.0,"seen_from: the chase camera: %s" % [chase])
    var inside: Array = share.call(Vector3(0,0.3,-4.0))
    check(inside.max()<0.05,"seen_from: in the beam: %s" % [inside])
    # Slantwise from behind one looks through a long piece of the beam: full strength would burn a white spot there.
    for degrees: float in [20.0,30.0,40.0,50.0,-30.0]:
        var back := Vector3.BACK.rotated(Vector3.UP,deg_to_rad(degrees))*cos(deg_to_rad(16.0))+Vector3.UP*sin(deg_to_rad(16.0))
        for i in 240:
            fx.update(STEP,1.0,1.0,side)
        var slant: Array = share.call(Vector3(0,0.79,0)+back*7.9,1.0) # the orbit camera of the game
        check(slant.max()<0.6 and slant.min()>0.1,"seen_from: in a blizzard, %.0f degrees off the tail: %s" % [degrees,slant])
    check(share.call(Vector3(7.5,1.6,-4.0),1.0).min()>0.9,"seen_from: in a blizzard from the side: full")
    # Round the van at the height of an orbit camera: no jump.
    for snow: float in [0.0,1.0]:
        var worst := 0.0
        var last: Array = []
        for i in 721:
            var a := TAU*i/720.0
            var now: Array = share.call(Vector3(sin(a)*7.0,1.6,cos(a)*7.0),snow)
            for k in last.size():
                worst = maxf(worst,absf(now[k]-last[k]))
            last = now
        check(worst<(0.1 if snow>0.0 else 0.06),"seen_from: snow %.0f: half a degree round the van changes at most %.3f" % [snow,worst])

func wall_at(z: float, size := Vector3(8,6,0.3), turn := 0.0, layer := 1) -> StaticBody3D:
    var body := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = size
    shape.shape = box
    body.add_child(shape)
    body.collision_layer = layer
    game.add_child(body)
    body.global_transform = game.lamps.global_transform*Transform3D(Basis(Vector3.UP,turn),Vector3(0,0.5,z-size.z*0.5))
    return body

func length_by_the_obstacle() -> void:
    side = aside()
    for snow: float in [0.0,1.0]:
        set_lamps(true,true,1.0,snow)
        rest(1.0,snow)
        for id: String in PAIRS:
            check(is_equal_approx(fx.length(id),fx.reach(id,snow)),"length_by_the_obstacle: free, snow %.0f: %s %.1f m" % [snow,id,fx.length(id)])
    check(fx.reach("head",1.0)>fx.reach("head",0.0) and fx.reach("head",1.0)<20.0,"length_by_the_obstacle: longer in the snow")
    set_lamps(true,true,1.0)
    rest()
    var free: float = fx.length("head")
    for front: float in [3.0,0.8]:
        for layer: int in [1,4]: # the world; a parked trailer
            var wall := wall_at(-2.1-front,Vector3(8,6,0.3),0.0,layer)
            await ticks(2)
            var step := 0.0
            var before: float = fx.length("head")
            for i in 240:
                fx.update(STEP,1.0,0.0,side)
                step = maxf(step,before-fx.length("head"))
                before = fx.length("head")
            check(absf(fx.length("head")-front)<0.15 and absf(fx.length("fog")-front)<0.25,"length_by_the_obstacle: a wall at %.1f m, layer %d: %.2f and %.2f m" % [front,layer,fx.length("head"),fx.length("fog")])
            check(step<free*0.35,"length_by_the_obstacle: it draws in by at most %.2f m in a frame" % step)
            wall.free()
            await ticks(2)
            rest()
            check(is_equal_approx(fx.length("head"),free),"length_by_the_obstacle: the wall is gone")
    # The lamps are switched on before a wall: no beam grows or shrinks there.
    set_lamps(false,false,1.0)
    var wall := wall_at(-5.1)
    await ticks(2)
    set_lamps(true,true,1.0)
    check(absf(fx.length("head")-3.0)<0.15,"length_by_the_obstacle: switched on before the wall: %.2f m at once" % fx.length("head"))
    # Nose to the wall: a ray that starts inside it would see nothing, and the cone would come out behind it.
    wall.free()
    wall = wall_at(-2.0)
    await ticks(2)
    rest()
    check(not cones("head")[0].visible and not cones("fog")[0].visible,"length_by_the_obstacle: nothing with the nose at the wall")
    wall.free()
    await ticks(2)
    # A trailer stops the light, but not the one that is hitched: in a sharp turn its bar comes near the lamps.
    var trailer: RigidBody3D = game.trailer_rig.trailers[3] # a high load
    var home := trailer.global_transform
    trailer.global_transform = game.lamps.global_transform*Transform3D(Basis.IDENTITY,Vector3(0,0,-5))
    await ticks(2)
    rest()
    check(fx.length("head")<free-1.0,"length_by_the_obstacle: a trailer in front: %.2f m" % fx.length("head"))
    game.trailer_rig.attached = trailer
    rest()
    check(is_equal_approx(fx.length("head"),free),"length_by_the_obstacle: its own trailer does not count")
    game.trailer_rig.attached = null
    trailer.global_transform = home

## No snow falls under a roof: in a tunnel, a hangar or a garage the beam is that of a clear night.
func weaker_under_a_roof() -> void:
    side = aside()
    set_lamps(true,true,1.0,1.0)
    rest(1.0,1.0)
    var open: Array = PAIRS.map(func(id: String) -> float: return fx.strength(id))
    set_lamps(true,true,1.0)
    rest()
    var clear: Array = PAIRS.map(func(id: String) -> float: return fx.strength(id))
    for height: float in [4.0,12.0]:
        var roof := wall_at(0.0,Vector3(12,0.4,14))
        roof.position += Vector3(0,height,0)
        await ticks(2)
        var step := 0.0
        var before: float = fx.strength("head")
        set_lamps(true,true,1.0,1.0)
        before = fx.strength("head")
        for i in 240:
            fx.update(STEP,1.0,1.0,side)
            step = maxf(step,absf(fx.strength("head")-before))
            before = fx.strength("head")
        var under: Array = PAIRS.map(func(id: String) -> float: return fx.strength(id))
        check(is_equal_approx(under[0],clear[0]) and is_equal_approx(under[1],clear[1]),"weaker_under_a_roof: %.0f m over the lamps: %s, in the open %s" % [height,under,open])
        check(step<0.1,"weaker_under_a_roof: by at most %.3f in a picture" % step)
        set_lamps(true,true,0.0,1.0)
        rest(0.0,1.0)
        check(not cones("head")[0].visible,"weaker_under_a_roof: none by day")
        roof.free()
        await ticks(2)
        rest(0.0,1.0)
        check(cones("head")[0].visible,"weaker_under_a_roof: out again by day, in the snow")
        rest(1.0,1.0)
        check(is_equal_approx(fx.strength("head"),open[0]),"weaker_under_a_roof: out again at night: %.3f" % fx.strength("head"))
    # A roof over the tail of the van alone is no roof over its beams.
    var behind := wall_at(3.0,Vector3(12,0.4,4))
    behind.position += Vector3(0,4,0)
    await ticks(2)
    rest(1.0,1.0)
    check(is_equal_approx(fx.strength("head"),open[0]),"weaker_under_a_roof: a roof behind the lamps does not count")
    behind.free()
    await ticks(2)

## Nobody looks for the roof while no lamp burns or no snow falls. What was over the lamps before must not count then:
## lamps that are switched on again in the garage would flash as in the blizzard outside.
func no_flash_after_a_pause() -> void:
    side = aside()
    for pause: Array in [["the lamps were off",false,1.0],["it did not snow",true,0.0]]:
        set_lamps(true,true,1.0)
        rest()
        var clear: float = fx.strength("head")
        set_lamps(true,true,1.0,1.0)
        rest(1.0,1.0)
        var open: float = fx.strength("head")
        set_lamps(pause[1],pause[1],1.0,pause[2]) # in the open
        var roof := wall_at(0.0,Vector3(12,0.4,14))
        roof.position += Vector3(0,4,0)
        await ticks(2)
        rest(1.0,pause[2])
        set_lamps(true,true,1.0,1.0)
        check(is_equal_approx(fx.strength("head"),clear),"no_flash_after_a_pause: %s: under the roof %.3f at once, in the open %.3f" % [pause[0],fx.strength("head"),open])
        # And the other way: in the garage the lamps go out, outside they are as in the blizzard at once.
        set_lamps(pause[1],pause[1],1.0,pause[2])
        roof.free()
        await ticks(2)
        rest(1.0,pause[2])
        set_lamps(true,true,1.0,1.0)
        check(is_equal_approx(fx.strength("head"),open),"no_flash_after_a_pause: %s: out again %.3f at once" % [pause[0],fx.strength("head")])

func rays_are_few() -> void:
    var count := func(night: float, seconds: float, step: float, snow := 0.0) -> int:
        var before: int = fx.casts
        for i in roundi(seconds/step):
            fx.update(step,night,snow,side)
        return fx.casts-before
    set_lamps(true,true,1.0)
    for rate: float in [30.0,60.0,144.0,1000.0]:
        var rays: int = count.call(1.0,5.0,1.0/rate)
        check(rays<=102 and rays>=60,"rays_are_few: %d rays in 5 s at %.0f pictures a second, both pairs" % [rays,rate])
    var snowy: int = count.call(1.0,5.0,1.0/60.0,1.0)
    check(snowy<=153 and snowy>=100,"rays_are_few: %d in a blizzard, with the one that looks for a roof" % snowy)
    check(count.call(0.0,5.0,1.0/60.0)==0,"rays_are_few: none by day")
    set_lamps(false,false,1.0)
    check(count.call(1.0,5.0,1.0/60.0,1.0)==0,"rays_are_few: none with the lamps off")
    set_lamps(true,false,1.0)
    var one: int = count.call(1.0,5.0,1.0/60.0)
    check(one<=51 and one>=30,"rays_are_few: %d with Q alone" % one)

## R, N and U put the van somewhere else: the first picture there has the length of that place.
func nothing_old_after_a_jump() -> void:
    set_lamps(true,true,1.0)
    rest()
    var free: float = fx.length("head")
    var wall := wall_at(-4.1)
    wall.global_position += Vector3(50,0,0)
    await ticks(2)
    fx.update(STEP*0.5,1.0,0.0,side) # the tick of the rays has just passed
    game._teleport(Vector3(50,200,0),0.0)
    game.car.freeze = true
    await ticks(2)
    side = aside()
    fx.update(STEP*0.5,1.0,0.0,side)
    check(absf(fx.length("head")-2.0)<0.15 and absf(fx.length("fog")-2.0)<0.25,"nothing_old_after_a_jump: %.1f m before, %.2f and %.2f m in the first picture after" % [free,fx.length("head"),fx.length("fog")])
    wall.free()
    game._teleport(Vector3(0,200,0),0.0)
    await ticks(2)
    side = aside()
    fx.update(STEP,1.0,0.0,side)
    check(is_equal_approx(fx.length("head"),free),"nothing_old_after_a_jump: long again at once where nothing stands")

## The game itself goes on, with its own clock and its own functions behind the keys: U in the mountain hangar and at
## the garage, E, R, N, J, L, Q, O. The first round makes what is made once.
func twenty_rounds() -> void:
    game.car.freeze = false
    game.set_process(true)
    game.set_physics_process(true)
    var fleet: Node3D = game.mountain_fleet
    var used := {}
    var counts: Array = []
    var vans := {}
    var trims := {}
    var flown := 0
    for i in 21:
        for target: int in [i%2,fleet.RETURN_TO_STOCK]:
            game.free_mode = true
            var spot: Transform3D = fleet.select_transform(target)
            game._teleport(spot.origin+Vector3.UP*0.68,spot.basis.get_euler().y)
            await ticks(2)
            game._garage_swap() # U
            vans[game.car.eight_by_eight_variant] = true
            await ticks(4)
        game.day_night.toggle() # L
        game.winter.toggle() # J
        game.lamps.set_headlights(true)
        game.lamps.set_fog(i%3>0)
        game.flight.start() # E
        await ticks(8)
        flown += int(game.flight.active)
        game.flight.stop()
        await ticks(2)
        game._recover() # R
        await ticks(2)
        game._new_run() # N
        await ticks(2)
        game.free_mode = true
        var at: Vector2 = game.garage.approach(i%3)
        game._teleport(Vector3(at.x,game.course.sample(at.x,at.y)+0.7,at.y),0.0)
        await ticks(2)
        game._garage_swap() # U
        trims[game.garage.active_id] = true
        await ticks(4)
        for id: String in PAIRS:
            for node: MeshInstance3D in cones(id):
                used[node.material_override] = true
        if i==0 or i==20:
            counts.append([fx.find_children("*","",true,false).size(),_users()])
    check(vans.size()==3 and trims.size()>1 and flown==21,"twenty_rounds: vans %s, trims %s, %d flights" % [vans.keys(),trims.keys(),flown])
    check(used.size()==2 and counts==[[4,4],[4,4]],"twenty_rounds: the same two materials, nodes and meshes with the shader: %s" % [counts])

## Meshes in the whole game that draw with the shader of the beams.
func _users() -> int:
    return game.find_children("*","GeometryInstance3D",true,false).filter(func(node: GeometryInstance3D) -> bool:
        var material := node.material_override as ShaderMaterial
        return material!=null and material.shader!=null and material.shader.resource_path==SHADER).size()
