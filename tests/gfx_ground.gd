extends SceneTree
## The ground keeps its heights, tyre surfaces, water and colour (tests/fixtures/gfx_ground.json, taken
## once by tests/gfx_ground_fixture.gd), and its meshes carry the wetness and rock masks in UV2.
## In the game only those meshes are dressed in the ground material of the profile, and the winter
## lays its snow in that material: no override, the same objects after the thaw.
## Run plain, with -- --mobile-quality and with -- --gfx-disable=ground.
const Terrain = preload("res://expedition_terrain.gd")
const GraphicsProfile = preload("res://graphics_profile.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const PATH := "res://tests/fixtures/gfx_ground.json"
var failures := 0
var course: Node3D

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func _run() -> void:
    if "--print-profile" in OS.get_cmdline_user_args():
        var graphics: Node = load("res://graphics_switch.gd").new()
        graphics.begin("user://graphics-test.cfg")
        print("PROFILE %s" % graphics.profile.id)
        graphics.free()
        quit()
        return
    course = Terrain.new()
    root.add_child(course)
    await process_frame
    height_and_surface_unchanged()
    wheels_roll_on_the_mesh()
    masks_are_continuous()
    masks_follow_the_ground()
    course.free()
    materials_per_profile()
    packages_without_pc_maps()
    a_phone_keeps_its_own_profile()
    phone_ground_samples()
    await only_ground_uses_it()
    print("FAILURES ",failures)
    quit(mini(failures,1))

func height_and_surface_unchanged() -> void:
    var points: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
    if not points is Array or points.is_empty():
        check(false,"reference %s is missing or unreadable (see tests/gfx_ground_fixture.gd)" % PATH)
        return
    var ground := RefCounted.new()
    ground.set_meta("expedition_terrain_surface",true)
    var wrong := {"height":[],"surface":[],"water":[],"colour":[]}
    for point: Dictionary in points:
        var x: float = point.x
        var z: float = point.z
        var y := Terrain.sample(x,z)
        var at := "%s (%.2f, %.2f)" % [point.zone,x,z]
        if absf(y-float(point.height))>0.001: wrong.height.append(at)
        # The reference height, so that a moved ground does not also change the answers below.
        var contact := Vector3(x,point.height,z)
        if course.tire_surface(contact,ground,"base")!=point.surface: wrong.surface.append(at)
        var water: float = course.water_y_at_contact(contact)
        var was: Variant = point.water
        if is_finite(water)!=(was!=null) or (was!=null and absf(water-float(was))>0.001): wrong.water.append(at)
        var colour: Color = Terrain._ground_color(x,z)
        for i in 3:
            if absf(colour[i]-float(point.color[i]))>0.000001:
                wrong.colour.append(at)
                break
    for kind: String in wrong:
        check(wrong[kind].is_empty(),"height_and_surface_unchanged: %s at %d points %s" % [kind,points.size(),", ".join(wrong[kind].slice(0,4))])

## The wheels roll on what is drawn: the terrain makes the shapes itself, to the last bit as `create_trimesh_shape` would.
func wheels_roll_on_the_mesh() -> void:
    var bodies := 0
    var faces := 0
    var other: PackedStringArray = []
    for body: Node in course.get_children():
        if not (body is StaticBody3D and body.has_meta("winter_ground")) or body.name=="SummitRoad": continue # the rock brings its faces along (tests/summit.gd)
        for part: MeshInstance3D in body.find_children("*","MeshInstance3D",false,false):
            var contact: CollisionShape3D = body.get_child(part.get_index()+1)
            var held: PackedVector3Array = contact.shape.get_faces()
            bodies += 1
            faces += held.size()/3
            if held!=part.mesh.create_trimesh_shape().get_faces(): other.append(body.name)
    check(bodies>250 and other.is_empty(),"wheels_roll_on_the_mesh: %d ground shapes, %d triangles, others: %s" % [bodies,faces,other.slice(0,4)])

## Vertices at the same place in two ground meshes must carry the same masks.
func masks_are_continuous() -> void:
    var seen := {} # millimetres -> [masks, mesh]
    var bare := 0
    var meshes := 0
    var shared := 0
    var outside := 0
    var step := 0.0
    var where := Vector2.ZERO
    for body: Node in course.get_children():
        if not (body is StaticBody3D and body.has_meta("winter_ground")) or body.name=="SummitRoad": continue # the rock has masks of its own (tests/summit.gd)
        for part: MeshInstance3D in body.find_children("*","MeshInstance3D",false,false):
            meshes += 1
            var arrays := part.mesh.surface_get_arrays(0)
            var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
            if arrays[Mesh.ARRAY_TEX_UV2]==null or arrays[Mesh.ARRAY_TEX_UV2].size()!=vertices.size():
                bare += 1
                continue
            var masks: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
            for i in vertices.size():
                var m := masks[i]
                outside += int(m.x<0.0 or m.x>1.0 or m.y<0.0 or m.y>1.0)
                var key := Vector2i(roundi(vertices[i].x*1000.0),roundi(vertices[i].z*1000.0))
                if not seen.has(key):
                    seen[key] = [m,meshes]
                elif seen[key][1]!=meshes:
                    shared += 1
                    var apart := maxf(absf(m.x-seen[key][0].x),absf(m.y-seen[key][0].y))
                    if apart>step:
                        step = apart
                        where = Vector2(vertices[i].x,vertices[i].z)
    check(meshes>0 and bare==0,"masks_are_continuous: every ground mesh carries masks (%d of %d without)" % [bare,meshes])
    check(shared>1000 and step<=0.001,"masks_are_continuous: %d shared vertices, largest difference %.5f at (%.2f, %.2f)" % [shared,step,where.x,where.y])
    check(bare==0 and outside==0,"masks stay within 0..1 (%d vertices outside)" % outside)

func masks(x: float,z: float) -> Vector2:
    return course.call("_ground_masks",x,z)

func masks_follow_the_ground() -> void:
    if not course.has_method("_ground_masks"):
        check(false,"the ground has no _ground_masks")
        return
    var rut := -344.0+sin((550.0-538.0)*0.115)*0.17
    var wet := {"the mud pit":Vector2(228,-199),"a rut of the clay climb":Vector2(rut+0.79,550),
        "a rut of the clay track":Vector2(Terrain.center_x(105.0)+0.79+0.09*sin(105.0*0.42),105),
        "the mill ford":Vector2(-6.2,238.9),"the stone ford":Vector2(468,65)}
    for place: String in wet:
        var at: Vector2 = wet[place]
        check(masks(at.x,at.y).x>0.75,"wet: %s %.2f" % [place,masks(at.x,at.y).x])
    var dry := {"between the ruts":Vector2(rut,550),"beside the climb":Vector2(rut+2.6,550),"the start":Vector2(8,-23),
        "the quarry floor":Vector2(-418,430),"the wash bay":Vector2(253,-196),"the meadow far from the mill ford":Vector2(140,240)}
    for place: String in dry:
        var at: Vector2 = dry[place]
        check(masks(at.x,at.y).x<0.05,"dry: %s %.2f" % [place,masks(at.x,at.y).x])
    check(masks(-418,430).y>0.99 and masks(-418,488).y>0.99,"rock: the quarry")
    check(masks(-344+5.9,558).y>0.9,"rock: the stone shoulder of the climb")
    check(masks(8,-23).y<0.01 and masks(228,-199).y<0.01,"no rock at the start or in the mud")
    # No steps: 5 cm apart the masks differ little, across every source and its borders.
    var lines := [[Vector2(-356,550),Vector2(-332,550)],[Vector2(-338,512),Vector2(-338,580)],[Vector2(200,-199),Vector2(262,-199)],
        [Vector2(-6,225),Vector2(-6,253)],[Vector2(70,239),Vector2(110,247)],[Vector2(-10,105),Vector2(5,105)],[Vector2(-4,70),Vector2(-4,140)],
        [Vector2(468,40),Vector2(468,90)],[Vector2(375,66),Vector2(560,66)],[Vector2(-418,300),Vector2(-418,560)]]
    var step := 0.0
    for line: Array in lines:
        var count := ceili(line[0].distance_to(line[1])/0.05)
        var last := masks(line[0].x,line[0].y)
        for i in range(1,count+1):
            var p: Vector2 = line[0].lerp(line[1],float(i)/count)
            var m := masks(p.x,p.y)
            step = maxf(step,maxf(absf(m.x-last.x),absf(m.y-last.y)))
            last = m
    check(step<0.25,"no steps in the masks: %.3f at most per 5 cm" % step)
    # The mesh holds what the function says; the slope can only add rock.
    var off := 0
    var steep := 0
    for body: Node in course.get_children():
        if not (body is StaticBody3D and body.has_meta("winter_ground")) or body.name=="SummitRoad": continue # the rock has masks of its own (tests/summit.gd)
        for part: MeshInstance3D in body.find_children("*","MeshInstance3D",false,false):
            var arrays := part.mesh.surface_get_arrays(0)
            if arrays[Mesh.ARRAY_TEX_UV2]==null: continue
            var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
            for i in range(0,vertices.size(),23):
                var held: Vector2 = arrays[Mesh.ARRAY_TEX_UV2][i]
                var place := masks(vertices[i].x,vertices[i].z)
                var normal_y: float = arrays[Mesh.ARRAY_NORMAL][i].y
                off += int(absf(held.x-place.x)>0.001 or held.y<place.y-0.001 or (normal_y>0.9 and held.y>place.y+0.001))
                steep += int(normal_y<0.7 and held.y>0.99)
    check(off==0,"the meshes hold these masks (%d sampled vertices differ)" % off)
    check(steep>0,"steep ground is rock (%d sampled vertices)" % steep)

func materials_per_profile() -> void:
    var phone := GraphicsProfile.resolve(&"mobile",true,false)
    var pc := GraphicsProfile.resolve(&"balanced",false,false)
    check(phone.get("ground_detail")==false and pc.get("ground_detail")==true
        and GraphicsProfile.resolve(&"ultra",false,false).get("ground_detail")==true
        and GraphicsProfile.resolve(&"balanced",false,true).get("ground_detail")==false,
        "ground_detail: the full shader on a PC, the phone shader on phones and in a browser")
    if not ResourceLoader.exists("res://ground_visuals.gd"):
        check(false,"there is no ground_visuals.gd")
        return
    var visuals: RefCounted = load("res://ground_visuals.gd").new()
    var light: ShaderMaterial = visuals.material_for(phone)
    var full: ShaderMaterial = visuals.material_for(pc)
    check(light==visuals.material_for(phone) and full==visuals.material_for(pc) and light!=full,"one material per profile")
    check(light.shader.resource_path=="res://ground_surface.gdshader" and full.shader.resource_path=="res://ground_surface_full.gdshader",
        "ground_detail chooses the shader")
    visuals.set_snow(0.4)
    check(is_equal_approx(snow_of(light),0.4) and is_equal_approx(snow_of(full),0.4),"set_snow reaches every material")
    var web := GraphicsProfile.resolve(&"balanced",false,true)
    var plain: ShaderMaterial = visuals.material_for(web)
    check(plain!=full and plain.shader==light.shader,"the material follows ground_detail, not only the profile id")
    check(is_equal_approx(snow_of(plain),0.4),"a material made later has the snow that lies")
    for material: ShaderMaterial in [light,full]:
        check(material.shader.get_shader_uniform_list().any(func(uniform: Dictionary) -> bool: return uniform.name=="snow_cover"),
            "%s reads snow_cover" % material.shader.resource_path.get_file())
    visuals.set_snow(0.0)
    # A data map read as a colour would be bent by the sRGB curve, and without mipmaps it shimmers.
    for material: ShaderMaterial in [light,full]:
        for uniform: Dictionary in material.shader.get_shader_uniform_list():
            if uniform.type!=TYPE_OBJECT: continue
            var texture := material.get_shader_parameter(uniform.name) as Texture2D
            var image: Image = texture.get_image() if texture!=null else null
            check(image!=null and image.is_compressed() and image.has_mipmaps(),"%s of %s is compressed and has mipmaps" % [uniform.name,material.shader.resource_path.get_file()])
    check(light.get_shader_parameter("maps").get_width()==512 and full.get_shader_parameter("maps").get_width()==1024,"512 on a phone, 1024 on a PC")

## A phone and a browser never get the full ground shader, so their packages leave its two maps out.
func packages_without_pc_maps() -> void:
    var presets := ConfigFile.new()
    presets.load("res://export_presets.cfg")
    var maps := Array(DirAccess.get_files_at("res://art/ground")).filter(func(file: String) -> bool: return file.ends_with(".png"))
    var pc_only := ["ground_1024.png","ground_normal_1024.png"]
    var wanted := {"Android":pc_only,"Web":pc_only,"Web Offline":pc_only,"Windows Desktop":[],"macOS":[]}
    var found := {}
    for section: String in presets.get_sections():
        if not presets.has_section_key(section,"exclude_filter"): continue
        var filters := str(presets.get_value(section,"exclude_filter")).split(",",false)
        found[presets.get_value(section,"name")] = maps.filter(func(file: String) -> bool:
            return Array(filters).any(func(filter: String) -> bool: return ("art/ground/"+file).matchn(filter.strip_edges())))
    for name: String in wanted:
        check(found.get(name)==wanted[name],"the %s package leaves out %s of the ground maps: %s" % [name,wanted[name],found.get(name)])
    var full: Array[String] = []
    for requested: StringName in [&"",&"mobile",&"balanced",&"ultra"]:
        for handheld: bool in [false,true]:
            if GraphicsProfile.resolve(requested,handheld,true).ground_detail:
                full.append("web %s handheld=%s" % [requested,handheld])
    if GraphicsProfile.resolve(&"",true,false).ground_detail:
        full.append("handheld default")
    check(full.is_empty(),"no full ground shader where its maps are not packed %s" % [full])

## Android packs no 1024 maps, so no --gfx-profile= may take a phone off its profile. The flags are
## read from the command line, so the game is asked in a process of its own.
func a_phone_keeps_its_own_profile() -> void:
    for case: Array in [[["--gfx-profile=ultra"],"ultra"],[["--mobile-quality","--gfx-profile=ultra"],"mobile"]]:
        var out: Array = []
        var args := ["--headless","--path",ProjectSettings.globalize_path("res://"),"--script","res://tests/gfx_ground.gd","--","--print-profile"]
        OS.execute(OS.get_executable_path(),args+case[0],out,true)
        var line := "PROFILE %s" % case[1]
        check(line in str(out).replace("\\n","\n"),"the game with %s takes the %s profile" % [" ".join(case[0]),case[1]])

## A weak phone pays for every sample of a pixel: in summer the 97 m patches are read at the vertices and
## only the 13 m pattern and the grit are left to the pixels. The winter can afford more: the snow reads
## the patches and the bent pattern at every pixel, or its drifts line up in a lattice on large triangles.
func phone_ground_samples() -> void:
    var code: String = load("res://ground_surface.gdshader").code
    code = RegEx.create_from_string("//[^\n]*").sub(code,"",true)
    var vertex := body_of(code,"void vertex()")
    var summer := body_of(code,"void fragment()")
    var winter := ""
    # A branch on a uniform is the same for every pixel: a sample inside it costs the summer nothing.
    while summer.contains("if (snow_cover > 0.0)"):
        var branch := body_of(summer,"if (snow_cover > 0.0)")
        winter += branch
        var from := summer.find("if (snow_cover > 0.0)")
        summer = summer.erase(from,summer.find(branch,from)+branch.length()-from)
    check(samples(summer)==["texture","texture"],"the phone ground: two samples a pixel in summer %s" % [samples(summer)])
    check(samples(winter)==["texture","texture"],"the phone ground: the snow reads its patches and pattern %s" % [samples(winter)])
    check(samples(vertex)==["textureLod"],"the phone ground: the patches at the vertices %s" % [samples(vertex)])

## The braces after `head`, with what they hold.
func body_of(code: String,head: String) -> String:
    var from := code.find("{",code.find(head))
    var depth := 0
    for i in range(from,code.length()):
        depth += int(code[i]=="{")-int(code[i]=="}")
        if depth==0: return code.substr(from,i-from+1)
    return ""

## The names of the texture reads in a piece of shader code, in their order.
func samples(code: String) -> Array:
    return RegEx.create_from_string("\\b(texture\\w*|texelFetch)\\s*\\(").search_all(code).map(
        func(found: RegExMatch) -> String: return found.get_string(1))

func only_ground_uses_it() -> void:
    var game: Node3D = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    for i in 20:
        await physics_frame
    course = game.course
    var meshes: Array[MeshInstance3D] = []
    for body: Node in course.get_children():
        if body is StaticBody3D and body.has_meta("winter_ground"):
            meshes.append_array(body.find_children("*","MeshInstance3D",false,false))
    var used := {}
    for part in meshes:
        used[part.get_active_material(0)] = true
    check(meshes.size()>25 and used.size()==1,"only_ground_uses_it: %d ground meshes share %d material" % [meshes.size(),used.size()])
    var ground: Material = meshes[0].get_active_material(0)
    var old: Material = course.ground_material()
    if GraphicsProfile.disabled("ground"):
        check(ground==old,"--gfx-disable=ground: the ground keeps the old material")
    else:
        var shader := "res://ground_surface.gdshader" if MobileQuality.wanted() else "res://ground_surface_full.gdshader"
        check(ground is ShaderMaterial and ground.shader.resource_path==shader,"only_ground_uses_it: the ground is dressed in %s" % shader.get_file())
        check(game.warmup.has(ground),"the ground material is warmed up")
    var ford := course.get_node("ShallowFord") as MeshInstance3D
    var many: Array[Node] = course.find_children("*","MultiMeshInstance3D",false,false)
    var forest: Array[Node] = course.get_node("Forest").get_children()
    check(forest.size()>50 and forest.all(func(n: MultiMeshInstance3D) -> bool: return n.material_override!=ground or ground==old),
        "only_ground_uses_it: none of the %d batches of trees" % forest.size())
    check((ford.material_override==old)==GraphicsProfile.disabled("water"),
        "only_ground_uses_it: not ShallowFord, which has the water of ford_visuals.gd")
    check(many.size()>50 and many.all(func(n: MultiMeshInstance3D) -> bool: return n.material_override==old),
        "only_ground_uses_it: the %d MultiMeshes keep the old material" % many.size())
    var strangers := 0
    for node: MeshInstance3D in game.find_children("*","MeshInstance3D",true,false):
        if ground==old or node in meshes or node.mesh==null: continue
        for i in node.mesh.get_surface_count():
            strangers += int(node.get_active_material(i)==ground)
    check(strangers==0,"only_ground_uses_it: nothing else wears the ground material (%d)" % strangers)
    await the_fog_of_the_scene(game,ground)
    winter_roundtrip(game,meshes)

## The ground of a phone lays the fog over itself: the engine's way of it is dear at so many pixels. It has to be the
## same fog, whoever has changed it and whenever the material was made.
func the_fog_of_the_scene(game: Node3D,ground: Material) -> void:
    var code: String = load("res://ground_surface.gdshader").code
    check(code.count("FOG = ")==1,"the_fog_of_the_scene: the phone ground writes its own")
    if GraphicsProfile.disabled("ground") or not MobileQuality.wanted():
        return
    var env: Environment = game.day_night.env
    var same := func(material: ShaderMaterial) -> bool:
        var tone := env.fog_light_color.srgb_to_linear()
        return (Vector4(tone.r,tone.g,tone.b,env.fog_density).is_equal_approx(material.get_shader_parameter("fog_tone"))
            and Vector2(env.fog_height,env.fog_height_density).is_equal_approx(material.get_shader_parameter("fog_low")))
    check(same.call(ground) and env.fog_enabled and env.fog_mode==Environment.FOG_MODE_EXPONENTIAL and env.fog_sun_scatter==0.0,"the_fog_of_the_scene: by day %s" % ground.get_shader_parameter("fog_tone"))
    var day := env.fog_light_color
    game.day_night.toggle()
    for i in 200:
        await physics_frame
    check(env.fog_light_color!=day and same.call(ground),"the_fog_of_the_scene: at night %s" % ground.get_shader_parameter("fog_tone"))
    game.atmosphere._write(0.3)
    check(is_equal_approx(env.fog_height_density,0.3) and same.call(ground),"the_fog_of_the_scene: over the water of the mill %s" % ground.get_shader_parameter("fog_low"))
    var later: ShaderMaterial = game.ground_visuals.material_for(GraphicsProfile.resolve(&"balanced",true,false))
    check(later!=ground and same.call(later),"the_fog_of_the_scene: and in a material made later")
    game.day_night.toggle()
    for i in 200:
        await physics_frame

func snow_of(material: Material) -> float:
    var amount: Variant = material.get_shader_parameter("snow_cover")
    return -1.0 if amount==null else float(amount)

## Summer, half, winter, another quality, summer, 20 times. The winter is advanced by hand in the
## steps of its own rates: 10 s give half of the cover, 1 s of thaw takes it all.
func winter_roundtrip(game: Node3D,meshes: Array[MeshInstance3D]) -> void:
    var winter: Node3D = game.winter
    var new_ground := not GraphicsProfile.disabled("ground")
    var own := GraphicsProfile.resolve(&"mobile" if MobileQuality.wanted() else &"balanced",MobileQuality.wanted(),false)
    var other := GraphicsProfile.resolve(&"balanced" if MobileQuality.wanted() else &"mobile",not MobileQuality.wanted(),false)
    var start: Material = meshes[0].get_active_material(0)
    var second: Material = null
    var wrong := {}
    var rounds := 20
    var expect := func(ok: bool,what: String) -> void:
        if not ok: wrong[what] = int(wrong.get(what,0))+1
    ## Every ground mesh shows `material` itself and `amount` of snow: in it, or with --gfx-disable=ground
    ## in the winter material laid over it.
    var shows := func(material: Material,amount: float) -> bool:
        if new_ground:
            return is_equal_approx(snow_of(material),amount) and meshes.all(func(part: MeshInstance3D) -> bool:
                return part.material_override==null and part.get_active_material(0)==material)
        if amount==0.0:
            return meshes.all(func(part: MeshInstance3D) -> bool: return part.material_override==null and part.get_active_material(0)==material)
        return is_equal_approx(snow_of(winter.snow_mat),amount) and meshes.all(func(part: MeshInstance3D) -> bool:
            return part.material_override==winter.snow_mat and part.mesh.surface_get_material(0)==material)
    for i in rounds:
        winter.toggle()
        winter.advance(10.0,false)
        expect.call(shows.call(start,0.5),"half of the snow")
        winter.advance(10.0,false)
        expect.call(shows.call(start,1.0),"the full winter")
        var changed := start
        if new_ground:
            changed = game.ground_visuals.material_for(other)
            game.course.dress_ground(changed)
            if i==0: second = changed
            expect.call(changed==second and changed!=start,"one material of the other quality")
        # No step of the winter between the change and the look: the snow is there at once.
        expect.call(shows.call(changed,1.0),"the change of quality in the winter")
        winter.toggle()
        winter.advance(1.0,false)
        expect.call(winter.cover==0.0 and shows.call(changed,0.0),"the thaw")
        if new_ground:
            game.course.dress_ground(game.ground_visuals.material_for(own))
            expect.call(game.ground_visuals.material_for(own)==start,"the first material again")
        expect.call(shows.call(start,0.0),"the summer")
    check(wrong.is_empty(),"winter_roundtrip: %d rounds, wrong %s" % [rounds,wrong])
    check(meshes.all(func(part: MeshInstance3D) -> bool: return part.material_override==null and part.mesh.surface_get_material(0)==start)
        and (not new_ground or (snow_of(start)==0.0 and snow_of(second)==0.0)),
        "winter_roundtrip: the same material objects, snow_cover 0 after the thaw")
