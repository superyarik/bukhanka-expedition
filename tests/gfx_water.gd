extends SceneTree
## The two fords: the drawn water and the height a wheel finds stay where they were in 0.42.0; the new look
## (ford_visuals.gd) flows one way without a jump, and its baked maps fit the ground.
## Run plain, with -- --mobile-quality and with -- --gfx-disable=water.
const Terrain = preload("res://expedition_terrain.gd")
const Fords = preload("res://ford_visuals.gd")
const GraphicsProfile = preload("res://graphics_profile.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const SINK := 0.022 # a contact is wet when it lies more than this under the water
# What is drawn and what a wheel is told differ at the pond by half of its disc.
const MILL_Y := -0.305
const STONE_Y := 2.844
const STONE_LEVEL := 2.85
const POND_Y := -0.735
var failures := 0
var course: Node3D

## Counts the flat glints of the old mill ford.
class Course extends Terrain:
    var glints := 0
    func _put(kind: String,p: Vector3,s: Vector3,c: Color,yaw: float=0.0,roll: float=0.0) -> void:
        glints += int(is_equal_approx(s.y,0.009))
        super(kind,p,s,c,yaw,roll)

class Errors extends Logger:
    var seen := PackedStringArray()
    func _log_error(_function: String,_file: String,_line: int,code: String,rationale: String,_notify: bool,_type: int,_traces: Array[ScriptBacktrace]) -> void:
        seen.append(rationale if rationale else code)

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func _run() -> void:
    course = Course.new()
    root.add_child(course)
    await physics_frame
    surface_and_contact_unchanged()
    uv_runs_downstream()
    if GraphicsProfile.disabled("water"):
        the_old_look_is_back()
    else:
        masks_fit_the_ground()
        profiles_give_their_material()
    course.free()
    flow_does_not_jump()
    shaders_are_cheap()
    await in_the_game()
    print("FAILURES ",failures)
    quit(mini(failures,1))

func mill() -> MeshInstance3D:
    return course.get_node("ShallowFord")

func stone() -> MeshInstance3D:
    return course.get_node("Destinations/StoneFord")

## The cross sections in the numbers of 0.42.0, [x, z of one bank, z of the other]: written out here,
## so that the test does not follow a change of the layout.
func mill_sections() -> Array:
    return range(79).map(func(i: int) -> Array:
        var x := -78.0+i*2.0
        var axis := 239.0+1.65*sin((x+5.0)*0.073)+0.027*(x+5.0)
        return [x,axis-3.4,axis+3.4])

func stone_sections() -> Array:
    return range(37).map(func(i: int) -> Array:
        var x := 395.0+i*4.0
        var axis := 65.0+2.1*sin((x-468.0)*0.041)
        var half := 7.3*lerpf(0.25,1.0,smoothstep(0.0,17.0,72.0-absf(x-468.0)))
        return [x,axis-half,axis+half])

func surface_and_contact_unchanged() -> void:
    # The water, its sections, where it is drawn, and under which height a contact is wet.
    for ford: Array in [["mill",mill(),mill_sections(),MILL_Y,MILL_Y],["stone",stone(),stone_sections(),STONE_Y,STONE_LEVEL]]:
        var label: String = "surface_and_contact_unchanged: the %s ford" % ford[0]
        var node: MeshInstance3D = ford[1]
        var sections: Array = ford[2]
        var faces := node.mesh.get_faces()
        check(node.global_transform==Transform3D.IDENTITY and faces.size()==(sections.size()-1)*6,"%s has %d triangles in place" % [label,faces.size()/3])
        var banks := PackedVector3Array()
        for section: Array in sections:
            banks.append_array([Vector3(section[0],ford[3],section[1]),Vector3(section[0],ford[3],section[2])])
        var used := {}
        var stray := 0
        for p in faces:
            var near := -1
            for i in banks.size():
                if banks[i].distance_to(p)<0.001: near = i
            stray += int(near<0)
            used[near] = true
        check(stray==0 and used.size()==banks.size(),"%s: its vertices are the %d points of the banks (%d stray)" % [label,banks.size(),stray])
        var wrong := PackedStringArray()
        var points := 0
        # On the joints, beside them and between them, from bank to bank.
        for i in sections.size()-1:
            for share: float in [0.0,0.01,0.5,0.99]:
                var x := lerpf(sections[i][0],sections[i+1][0],share)
                var lo := lerpf(sections[i][1],sections[i+1][1],share)
                var hi := lerpf(sections[i][2],sections[i+1][2],share)
                for place: Array in [[lo-0.03,false],[lo+0.03,true],[lerpf(lo,hi,0.25),true],[(lo+hi)*0.5,true],[lerpf(lo,hi,0.75),true],[hi-0.03,true],[hi+0.03,false]]:
                    points += 1
                    var z: float = place[0]
                    var at := "(%.2f, %.2f)" % [x,z]
                    var drawn := drawn_y(faces,i*6,x,z)
                    if is_finite(drawn)!=place[1] or (place[1] and absf(drawn-ford[3])>0.001): wrong.append("drawn "+at)
                    # A wheel deep under water, just wet, just dry and lifted over it.
                    for wheel: Array in [[-0.6,true],[-SINK-0.002,true],[-SINK+0.002,false],[0.0,false],[0.4,false]]:
                        var found: float = course.water_y_at_contact(Vector3(x,ford[4]+wheel[0],z))
                        var want: bool = place[1] and wheel[1]
                        if is_finite(found)!=want or (want and absf(found-ford[3])>0.001): wrong.append("contact %+.3f at %s" % [wheel[0],at])
        check(points>800 and wrong.is_empty(),"%s: the drawn height and the contacts at %d points %s" % [label,points,", ".join(wrong.slice(0,4))])
        check(not is_finite(course.water_y_at_contact(Vector3(sections[0][0]-0.05,ford[4]-0.5,(sections[0][1]+sections[0][2])*0.5)))
            and not is_finite(course.water_y_at_contact(Vector3(sections[-1][0]+0.05,ford[4]-0.5,(sections[-1][1]+sections[-1][2])*0.5))),label+" ends where it ended")
    var pond: Array[Node] = course.find_children("*","MeshInstance3D",false,false).filter(func(part: MeshInstance3D) -> bool: return part.mesh is CylinderMesh)
    check(pond.size()==1 and pond[0].position==Vector3(-126,-0.75,-339) and pond[0].scale==Vector3(58,1,37)
        and pond[0].material_override is StandardMaterial3D and pond[0].material_override.albedo_color==Color("#668d8e"),"the pond lies as it lay, in its own material")
    for wheel: Array in [[-0.6,true],[-SINK-0.002,true],[-SINK+0.002,false],[0.4,false]]:
        check(is_finite(course.water_y_at_contact(Vector3(-126.0+57.0,POND_Y+wheel[0],-339)))==wheel[1],"the pond: a contact at %+.3f is %s" % [wheel[0],"wet" if wheel[1] else "dry"])
    check(not is_finite(course.water_y_at_contact(Vector3(-126.0+57.8,POND_Y-0.5,-339))),"the pond ends at its edge")

## The height of the triangles over (x, z), looked for from the vertex `first` on through one segment.
func drawn_y(faces: PackedVector3Array,first: int,x: float,z: float) -> float:
    for t in range(first,first+6,3):
        var a := faces[t]
        var ab := faces[t+1]-a
        var ac := faces[t+2]-a
        var area := ab.x*ac.z-ab.z*ac.x
        var u := ((x-a.x)*ac.z-(z-a.z)*ac.x)/area
        var v := (ab.x*(z-a.z)-ab.z*(x-a.x))/area
        if u>=-0.0001 and v>=-0.0001 and u+v<=1.0001:
            return a.y+ab.y*u+ac.y*v
    return -INF

func uv_runs_downstream() -> void:
    for ford: Array in [["mill",mill(),mill_sections()],["stone",stone(),stone_sections()]]:
        var arrays: Array = ford[1].mesh.surface_get_arrays(0)
        var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
        var way := [0.0]
        for i in range(1,ford[2].size()):
            var from: Array = ford[2][i-1]
            var to: Array = ford[2][i]
            way.append(way[-1]+Vector2(to[0]-from[0],(to[1]+to[2]-from[1]-from[2])*0.5).length())
        var wrong := 0
        for i in vertices.size():
            var at := 0
            while absf(ford[2][at][0]-vertices[i].x)>0.001: at += 1
            var bank := 0.0 if absf(vertices[i].z-ford[2][at][1])<0.001 else 1.0
            # The old shader of the stone ford counts its ripples in sections.
            var share: float = at/36.0 if GraphicsProfile.disabled("water") and ford[0]=="stone" else way[at]/way[-1]
            wrong += int(uvs[i].distance_to(Vector2(share,bank))>0.00001)
        check(wrong==0 and way[-1]>ford[2][-1][0]-ford[2][0][0],
            "uv_runs_downstream: the %s ford, U the share of %.1f m towards +X, V from bank to bank (%d of %d vertices differ)" % [ford[0],way[-1],wrong,vertices.size()])

func the_old_look_is_back() -> void:
    check(course.fords==null and course.get_node_or_null("Fords")==null,"--gfx-disable=water: no node of the new look")
    check(course.glints==72,"--gfx-disable=water: the %d flat glints of the mill ford" % course.glints)
    check(mill().material_override==course.ground_material(),"--gfx-disable=water: the mill ford wears the material of the ground")
    var old: Material = stone().material_override
    check(old is ShaderMaterial and old.shader.resource_path.is_empty() and "TIME*2.9" in old.shader.code,"--gfx-disable=water: the stone ford has its old shader")

## The maps are baked by tools/bake_fords.gd: after a change of the ground they have to be baked again.
func masks_fit_the_ground() -> void:
    check(course.glints==0,"the new look builds no flat glints")
    for ford: Array in [[&"mill",mill(),mill_sections()],[&"stone",stone(),stone_sections()]]:
        var deep: float = Fords.FORDS[ford[0]].deep
        var bed := picture(Fords.ART+"%s.png" % ford[0])
        var flow := picture(Fords.ART+"%s_flow.png" % ford[0])
        check(bed.get_size()==Fords.MAP_SIZE and flow.get_size()==Fords.MAP_SIZE,"masks_fit_the_ground: the maps of the %s ford are %s" % [ford[0],bed.get_size()])
        var lines: Array = ford[2]
        var way := [0.0]
        for i in range(1,lines.size()):
            way.append(way[-1]+Vector2(lines[i][0]-lines[i-1][0],(lines[i][1]+lines[i][2]-lines[i-1][1]-lines[i-1][2])*0.5).length())
        var samples := 0
        var apart := 0.0
        var backwards := 0
        var rims := [0.0,0.0]
        var wet := 0
        for x in range(1,Fords.MAP_SIZE.x,3):
            var at: float = (x+0.5)/Fords.MAP_SIZE.x*way[-1]
            var i := 0
            while way[i+1]<at: i += 1
            var t := inverse_lerp(way[i],way[i+1],at)
            for y in range(0,Fords.MAP_SIZE.y,3):
                var v := (y+0.5)/Fords.MAP_SIZE.y
                var z := lerpf(lerpf(lines[i][1],lines[i+1][1],t),lerpf(lines[i][2],lines[i+1][2],t),v)
                var real := clampf(ford[1].mesh.get_aabb().position.y-ground(lerpf(lines[i][0],lines[i+1][0],t),z),-Fords.DRY,deep)
                var held := bed.get_pixel(x,y)
                apart = maxf(apart,absf(held.r*(deep+Fords.DRY)-Fords.DRY-real))
                samples += 1
                if real>0.02:
                    wet += 1
                    backwards += int(flow.get_pixel(x,y).r<0.5)
        check(samples>900 and wet>200 and apart<0.02,"masks_fit_the_ground: the %s ford, %d samples of the depth, at most %.3f m from the ground" % [ford[0],samples,apart])
        check(backwards==0,"masks_fit_the_ground: the %s ford runs downstream everywhere (%d of %d against it)" % [ford[0],backwards,wet])
        for x in Fords.MAP_SIZE.x:
            for bank in 2:
                rims[bank] = maxf(rims[bank],bed.get_pixel(x,bank*(Fords.MAP_SIZE.y-1)).b)
        check(rims.max()<0.25,"masks_fit_the_ground: the %s ford ends at both banks (%.2f and %.2f)" % [ford[0],rims[0],rims[1]])

func picture(path: String) -> Image:
    return (load(path) as Texture2D).get_image()

func ground(x: float,z: float) -> float:
    var query := PhysicsRayQueryParameters3D.create(Vector3(x,60,z),Vector3(x,-20,z))
    while true:
        var hit := course.get_world_3d().direct_space_state.intersect_ray(query)
        if hit.is_empty(): return INF
        if hit.collider.has_meta("winter_ground"): return hit.position.y
        query.exclude += [hit.rid] # a building
    return INF

func profiles_give_their_material() -> void:
    var phone := GraphicsProfile.resolve(&"mobile",true,false)
    var pc := GraphicsProfile.resolve(&"balanced",false,false)
    check(phone.water_detail==false and pc.water_detail==true and GraphicsProfile.resolve(&"ultra",false,false).water_detail==true
        and GraphicsProfile.resolve(&"ultra",false,true).water_detail==false and GraphicsProfile.resolve(&"",true,true).water_detail==false,
        "water_detail: the full water on a PC, the simple one on phones and in every browser")
    check(shader_of(mill())==Fords.SIMPLE and shader_of(stone())==Fords.SIMPLE,"without a profile the water is the simple one")
    var fords: Node3D = course.fords
    fords.set_light({&"daylight":Vector3(0.1,0.2,0.3)})
    var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
    var gone: Array[WeakRef] = []
    for profile: Dictionary in [phone,pc,phone]:
        for id: StringName in Fords.FORDS:
            gone.append(weakref(fords.mesh_of(id).material_override))
            fords.bind_ford(id,fords.mesh_of(id),fords.length_of(id),profile)
            var material: ShaderMaterial = fords.mesh_of(id).material_override
            check(shader_of(fords.mesh_of(id))==(Fords.FULL if profile.water_detail else Fords.SIMPLE) and material.get_shader_parameter("daylight")==Vector3(0.1,0.2,0.3),
                "the %s profile: the %s ford has its shader and the light that shines" % [profile.id,id])
            check(fords.is_processing()!=profile.water_detail,"the %s profile %s the lamps of the van" % [profile.id,"leaves the engine" if profile.water_detail else "follows"])
            check((material.get_shader_parameter("current")!=null)==profile.water_detail,"the %s profile %s the map of the stream" % [profile.id,"loads" if profile.water_detail else "does not load"])
    check(gone.all(func(old: WeakRef) -> bool: return old.get_ref()==null) and Performance.get_monitor(Performance.OBJECT_NODE_COUNT)==nodes,
        "phone, PC, phone: nothing of the former looks stays")
    check(fords.mesh_of(&"mill")==mill() and fords.mesh_of(&"stone")==stone() and mill().material_override!=stone().material_override
        and mill().material_override.shader==stone().material_override.shader,"both fords: one shader, a material each")
    check(mill().material_override.get_shader_parameter("phase")!=stone().material_override.get_shader_parameter("phase"),"the fords do not move in step")

func shader_of(water: MeshInstance3D) -> String:
    return water.material_override.shader.resource_path

## The code of a shader with its includes, without the comments.
func code_of(path: String) -> String:
    var code := FileAccess.get_file_as_string(path)
    for found in RegEx.create_from_string("#include \"(.+)\"").search_all(code):
        code = code.replace(found.get_string(),FileAccess.get_file_as_string(found.get_string(1)))
    return RegEx.create_from_string("//[^\n]*").sub(code,"",true)

func number(code: String,name: String) -> float:
    return RegEx.create_from_string("const float %s = ([0-9.]+);" % name).search(code).get_string(1).to_float()

func formula(code: String,name: String) -> String:
    var found := RegEx.create_from_string("float %s = ([^;]+);" % name).search(code)
    return found.get_string(1) if found!=null else ""

func whole(x: float) -> bool:
    return absf(x-roundf(x))<0.0001

func flow_does_not_jump() -> void:
    var hour: float = ProjectSettings.get_setting("rendering/limits/time/time_rollover_secs")
    var simple := code_of(Fords.SIMPLE)
    # Only whole tiles are taken off the way: fract() in front of every place where the time comes in.
    check(simple.count("TIME")==1 and formula(simple,"way")=="(TIME + phase) * speed" and simple.count("fract(way * ")==2
        and RegEx.create_from_string("\\bway\\b").search_all(simple).size()==3,"flow_does_not_jump: the simple water slides by parts of a tile")
    var full := code_of(Fords.FULL)
    for id: StringName in Fords.FORDS:
        var speed: float = Fords.FORDS[id].speed
        for rate: String in ["SMALL_RATE","LARGE_RATE"]:
            var tiles := hour*speed*number(simple,rate)
            check(tiles>0.0 and whole(tiles),"flow_does_not_jump: %s, TIME starts anew after %.3f tiles of %s" % [id,tiles,rate])
    check(whole(hour/number(full,"CYCLE")),"flow_does_not_jump: TIME starts anew after %.2f cycles of the full water" % (hour/number(full,"CYCLE")))
    # The two copies start anew half a cycle apart, each where its share is 0.
    check(formula(full,"first")=="fract(turn)" and formula(full,"second")=="fract(turn + 0.5)" and "mix(two, one, seen)" in full,"flow_does_not_jump: two copies, half a cycle apart")
    var seen := Expression.new()
    seen.parse(formula(full,"seen"),["first"])
    var share := func(first: float) -> float: return seen.execute([first])
    check(is_zero_approx(share.call(0.0)) and is_zero_approx(share.call(1.0)) and is_equal_approx(share.call(0.5),1.0) and is_equal_approx(share.call(0.25),0.5),
        "flow_does_not_jump: a copy is unseen where it starts anew (%.2f and %.2f), and only the other one is seen" % [share.call(0.0),share.call(1.0)])
    var tile := picture(Fords.ART+"ripples.png")
    var size := tile.get_width()
    var steps := steps_of(tile)
    check(steps[0]<=steps[1],"flow_does_not_jump: the tile has no seam (%.3f from edge to edge, at most %.3f between lines inside)" % steps)
    steps = steps_of(tile.get_region(Rect2i(0,0,size-3,size-3)))
    check(steps[0]>steps[1]*1.5,"flow_does_not_jump: with three lines less it would have one (%.3f, %.3f)" % steps)

## How much two neighbouring lines of a tile differ on average: over its edge (the larger of both directions)
## and, the largest, inside.
func steps_of(tile: Image) -> Array:
    var size := tile.get_width()
    var inside := 0.0
    var seam := 0.0
    for k in size:
        var across := 0.0
        var down := 0.0
        for i in size:
            across += far(tile.get_pixel(k,i),tile.get_pixel((k+1)%size,i))/size
            down += far(tile.get_pixel(i,k),tile.get_pixel(i,(k+1)%size))/size
        if k==size-1: seam = maxf(across,down)
        else: inside = maxf(inside,maxf(across,down))
    return [seam,inside]

func far(a: Color,b: Color) -> float:
    return maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))

func shaders_are_cheap() -> void:
    for path: String in [Fords.SIMPLE,Fords.FULL]:
        var code := code_of(path)
        check(not code.contains("SCREEN_TEXTURE") and not code.contains("DEPTH_TEXTURE") and not code.contains("hint_screen") and not code.contains("hint_depth") and not code.contains("hint_normal_roughness"),
            "%s reads neither the screen nor its depth" % path.get_file())
    var simple := code_of(Fords.SIMPLE)
    var fragment := simple.substr(simple.find("void fragment()"))
    check("unshaded" in simple and "shadows_disabled" in simple and not "ALPHA" in simple and not "void light()" in simple,"the simple water is opaque and asks for no light")
    check(fragment.count("texture(")==3 and simple.count("texture(")==3,"the simple water: three samples a pixel (%d)" % fragment.count("texture("))
    var bytes := 0
    for file in DirAccess.get_files_at(Fords.ART):
        if file.ends_with(".import"):
            var config := ConfigFile.new()
            config.load(Fords.ART+file)
            bytes += FileAccess.get_file_as_bytes(config.get_value("remap","path")).size()
            check(config.get_value("params","compress/mode")==0 and config.get_value("params","detect_3d/compress_to")==0
                and config.get_value("params","mipmaps/generate")==(file=="ripples.png.import"),"%s: lossless; mipmaps only for the tile" % file)
    check(bytes>10000 and bytes<=60000,"the maps take %d bytes in a package" % bytes)

func in_the_game() -> void:
    var game: Node3D = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    for i in 20:
        await physics_frame
    course = game.course
    if GraphicsProfile.disabled("water"):
        await the_old_look_is_back_in(game)
        return
    var simple := MobileQuality.wanted()
    var waters: Array[MeshInstance3D] = [mill(),stone()]
    for water in waters:
        check(shader_of(water)==(Fords.SIMPLE if simple else Fords.FULL),"the game dresses %s in %s" % [water.name,shader_of(water).get_file()])
        check(game.warmup.has(water.material_override),"the water of %s is warmed up" % water.name)
    var of := func(name: StringName) -> Variant: return waters[0].material_override.get_shader_parameter(name)
    var day: Vector3 = of.call(&"daylight")
    var sky: Color = of.call(&"sky_low")
    check(day.y>0.5 and waters[1].material_override.get_shader_parameter(&"daylight")==day,"by day the light falls on both waters: %s" % day)
    var painted := [0]
    game.day_night.repainted.connect(func() -> void: painted[0] += 1)
    for i in 10:
        await physics_frame
    check(painted[0]==0,"a day that does not change hands over no light (%d)" % painted[0])
    game.day_night.toggle()
    game.day_night.advance(2.0,0.0)
    var night: Vector3 = of.call(&"daylight")
    # In sRGB, as the shader needs it: in linear values the water under the eye was black.
    check(painted[0]>0 and night.y<day.y*0.4 and night.y>day.y*0.2 and night.z>night.x and of.call(&"sky_low").v<sky.v*0.6,"at night the water is dark and blue, not black: %s" % night)
    # The engine refuses a second connection of the same kind with an error.
    var errors := Errors.new()
    OS.add_logger(errors)
    game._apply_graphics(game.day_night.env,game.day_night.sun)
    OS.remove_logger(errors)
    check(errors.seen.is_empty(),"another profile in the running game connects nothing twice %s" % ", ".join(errors.seen))
    await the_headlights_reach_the_water(game,of,simple)
    game.day_night.toggle()
    game.day_night.advance(2.0,1.0)
    check(of.call(&"sky_low")!=sky and of.call(&"daylight").y>night.y*2.0,"the light of the winter reaches the water")
    await no_ruts_under_water(game)
    if not simple:
        check(of.call(&"snow")==1.0,"the water hides the snow of the bed")

func the_headlights_reach_the_water(game: Node3D,of: Callable,simple: bool) -> void:
    var lit := func() -> Variant:
        await physics_frame
        await process_frame
        await process_frame
        return of.call(&"lamp_light")
    check(await lit.call()==null,"far from the fords the water gets no lamp")
    game._teleport(Vector3(-5,ground(-5,230)+0.64,230),PI)
    var head: Variant = await lit.call()
    if not simple:
        check(head==null,"the full water has real lamps, no copy of them")
        return
    var at: Vector4 = of.call(&"lamp_at")
    check(head is Vector3 and head.x>1.0 and Vector3(at.x,at.y,at.z).distance_to(game.car.global_position)<4.0,"the simple water sees the headlights: %s" % head)
    check(stone().material_override.get_shader_parameter(&"lamp_light")==null,"the other ford, far away, does not")
    game.lamps.set_headlights(false)
    game.lamps.set_fog(true)
    var fog: Variant = await lit.call()
    check(fog.x>1.0 and fog!=head and is_equal_approx(of.call(&"lamp_at").w,1.0/game.lamps.fog_beams[0].spot_range),"without them it sees the fog lamps: %s" % fog)
    game.lamps.set_headlights(true)
    check(await lit.call()==head,"with both it shows the headlights")
    game._teleport(Vector3(8,ground(8,-5)+0.64,-5),PI)
    check(await lit.call()==Vector3.ZERO,"the beam goes with the van")
    game.lamps.set_fog(false)

## The full water is clear and is drawn before the ruts in the snow: a rut on the bed would lie over it.
## No grass grows on the bed, so the summer leaves no ribbon there.
func no_ruts_under_water(game: Node3D) -> void:
    var x := -5.0
    var middle: float = course._stream_z(x)
    var tracks: Node3D = game.winter.tracks
    game.winter.toggle()
    game.winter.advance(1.0,false)
    if not MobileQuality.wanted():
        check(mill().material_override.get_shader_parameter(&"snow")==game.winter.cover and game.winter.haze>0.9,"the bed turns white with the ground (%.2f), not with the air (%.2f)" % [game.winter.cover,game.winter.haze])
    game.winter.advance(25.0,false)
    game._teleport(Vector3(x,ground(x,middle-9.0)+0.64,middle-9.0),PI)
    for i in 60:
        await physics_frame
    game.set_mode(2,false)
    Input.action_press("Throttle")
    for i in 1500:
        await physics_frame
        if game.car.position.z>middle+9.0: break
    Input.action_release("Throttle")
    var points: PackedVector3Array = tracks.vertices.duplicate()
    var tints: PackedColorArray = tracks.colors.duplicate()
    for part: MeshInstance3D in tracks.baked:
        points.append_array(part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
        tints.append_array(part.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR])
    var banks := [0,0]
    var wet := 0
    var deepest := 0.0
    for i in points.size():
        if absf(points[i].z-middle)>3.4: banks[int(points[i].z>middle)] += 1
        if tints[i].a>0.0 and is_finite(course.water_y_at_contact(points[i]-Vector3.UP*SINK)):
            wet += 1
            deepest = maxf(deepest,MILL_Y-points[i].y)
    check(banks.min()>40 and wet==0,"no_ruts_under_water: ruts in the snow of both banks (%s points), %d of them in the mill ford, down to %.2f m" % [banks,wet,deepest])

func the_old_look_is_back_in(game: Node3D) -> void:
    check(course.fords==null and mill().material_override==course.ground_material(),"--gfx-disable=water: the same in the game")
    game.day_night.toggle()
    game.day_night.advance(2.0,0.0)
    await process_frame
    check(game.day_night.repainted.get_connections().is_empty(),"--gfx-disable=water: nobody asks for the light")
