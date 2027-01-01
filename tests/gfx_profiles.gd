extends SceneTree
## The choice of the graphics: what each device gets for it, the file that keeps it, and the way from one
## profile to another in the running game. Run plain, with -- --mobile-quality, with
## -- --gfx-profile=ultra and with -- --gfx-disable=msaa. Run with --fixed-fps 120.
const GraphicsProfile = preload("res://graphics_profile.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const Settings = preload("res://graphics_settings.gd")
const Switch = preload("res://graphics_switch.gd")
const ShaderWarmup = preload("res://shader_warmup.gd")
const Menu = preload("res://graphics_menu.gd")
const Guard = preload("res://graphics_guard.gd")
const Rehearsal = preload("res://graphics_rehearsal.gd")
const WebShaders = preload("res://web_shaders.gd")
const TEST_FILE := "user://graphics-test.cfg" # of every game that a test starts
const OTHERS := ["user://settings.cfg","user://logbook.cfg","user://expedition-best-v2.cfg"]
const BOAT := 2 # a trailer
const BusRoutes = preload("res://bus_routes.gd")
const HaulRoutes = preload("res://haul_routes.gd")
var failures := 0
var game: Node3D
var car: Vehicle
var phone := MobileQuality.wanted()

class Errors extends Logger:
    var seen := PackedStringArray()
    func _log_error(_function: String,_file: String,_line: int,code: String,rationale: String,_notify: bool,_type: int,_traces: Array[ScriptBacktrace]) -> void:
        seen.append(rationale if rationale else code)

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func write(path: String, text: String) -> void:
    var file := FileAccess.open(path,FileAccess.WRITE)
    file.store_string(text)
    file.close()

func bytes(path: String) -> PackedByteArray:
    return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()

## name -> [handheld, web]
const DEVICES := {"a phone":[true,false],"a touch browser":[true,true],"a PC":[false,false],"a desktop browser":[false,true]}

func resolve_matrix() -> void:
    for device: String in DEVICES:
        var handheld: bool = DEVICES[device][0]
        var web: bool = DEVICES[device][1]
        var got := {}
        for choice in Settings.CHOICES:
            got[choice] = GraphicsProfile.resolve(choice,handheld,web)
        check(got[&"auto"].id==(&"mobile" if handheld else &"balanced"),"resolve_matrix: Auto on %s is %s" % [device,got[&"auto"].id])
        check([&"mobile",&"balanced",&"ultra"].all(func(id: StringName) -> bool: return got[id].id==id),"resolve_matrix: %s takes each of the three when asked for it" % device)
        check(got[&"mobile"]==GraphicsProfile.resolve(&"mobile",true,false),"resolve_matrix: «mobile» is the same on %s as on a phone" % device)
        var smooth := Settings.CHOICES.map(func(id: StringName) -> int: return got[id].msaa)
        check(smooth==([0,0,0,Viewport.MSAA_4X] if device=="a PC" else [0,0,0,0]),"resolve_matrix: smooth edges only for «Высокий» on a PC: %s on %s" % [smooth,device])
        for id: StringName in [&"balanced",&"ultra"]:
            var has: Dictionary = got[id]
            var pc := device=="a PC"
            check([has.forest_detail,has.ground_detail,has.glow,has.beams,has.haze==GraphicsProfile.HAZE_LAYERS]==[pc,pc,pc,pc,pc],"resolve_matrix: trees of cards, the full ground, halos, beams and haze in layers for %s on a PC only, not on %s" % [id,device])
            check(has.water_detail==pc and has.van_shade==not handheld,"resolve_matrix: %s on %s: full water %s, van shade %s" % [id,device,has.water_detail,has.van_shade])
            check(is_equal_approx(has.scale_3d,1.0) and has.shadow_m==(55.0 if id==&"balanced" else 90.0),"resolve_matrix: %s on %s: full resolution, the sun's shadow to %.0f m" % [id,device,has.shadow_m])
            if handheld:
                # What a phone may gain: numbers, and no other shader of anything.
                var gains: Array = got[&"mobile"].keys().filter(func(key: String) -> bool: return has[key]!=got[&"mobile"][key])
                check(has.in_post and gains==(["id","shadow_m","scale_3d","in_post"] if web else ["id","shadow_m","scale_3d","in_post","grass_ratio","grass_to_m","dust_cap","dust_life","exhaust_cap","puff_wide"]),"resolve_matrix: %s on %s changes %s" % [id,device,gains])
            var grass := [0.25,25.0] if web else [0.6,45.0] if id==&"balanced" else [1.0,60.0]
            check([has.grass_ratio,has.grass_to_m]==grass and has.dust_cap==(24 if web else 96),"resolve_matrix: %s on %s: grass %s, %d puffs of dust" % [id,device,[has.grass_ratio,has.grass_to_m],has.dust_cap])

## The command line, then the file, then Auto.
func order_of_the_decision() -> void:
    for case: Array in [[[],&"auto",&"auto"],[[],&"ultra",&"ultra"],[["--gfx-profile=mobile"],&"ultra",&"mobile"],[["--gfx-profile=auto"],&"ultra",&"auto"],
        [["--gfx-profile=best"],&"ultra",&"ultra"],[["--gfx-profile=ultra","--mobile-quality"],&"balanced",&"mobile"],[["--gfx-disable=glow","--touch"],&"balanced",&"balanced"]]:
        var got := Switch.first_choice(PackedStringArray(case[0]),case[1])
        check(got==case[2],"order: %s with «%s» in the file starts with %s" % [case[0],case[1],got])

func file_of(text: String) -> Settings:
    var settings := Settings.new(TEST_FILE)
    write(TEST_FILE,text)
    return settings

func roundtrip_settings() -> void:
    var settings := Settings.new(TEST_FILE)
    DirAccess.remove_absolute(TEST_FILE)
    check(settings.load_choice()==&"auto" and not FileAccess.file_exists(TEST_FILE),"roundtrip_settings: no file is Auto, and reading makes none")
    for choice in Settings.CHOICES:
        check(settings.save_choice(choice)==OK and Settings.new(TEST_FILE).load_choice()==choice,"roundtrip_settings: %s comes back" % choice)
    var cfg := ConfigFile.new()
    cfg.load(TEST_FILE)
    check(cfg.get_sections()==PackedStringArray(["graphics"]) and cfg.get_value("graphics","schema")==1 and cfg.get_value("graphics","profile")=="ultra","roundtrip_settings: the file says schema 1 and the profile")
    for bad: Array in [["broken","[graphics\nprofile==ultra\n\"\"\""],["binary","\u0001\u0002[["],["empty",""],["an unknown value","[graphics]\nschema=1\nprofile=\"best\"\n"],["a number","[graphics]\nschema=1\nprofile=3\n"],
        ["a newer schema","[graphics]\nschema=2\nprofile=\"ultra\"\n"],["no schema","[graphics]\nprofile=\"ultra\"\n"],["a schema of words","[graphics]\nschema=\"one\"\nprofile=\"ultra\"\n"]]:
        settings = file_of(bad[1])
        var before := bytes(TEST_FILE)
        Engine.print_error_messages = false # the engine tells of the broken one
        var got := settings.load_choice()
        Engine.print_error_messages = true
        check(got==&"auto" and bytes(TEST_FILE)==before,"roundtrip_settings: %s is Auto and the file is left alone" % bad[0])
        check(settings.save_choice(&"mobile")==OK and settings.load_choice()==&"mobile","roundtrip_settings: %s is mended by the next save" % bad[0])
    DirAccess.remove_absolute(TEST_FILE)

## exclude_filter of the packages without the maps of a PC, by name of the preset.
func left_out() -> Dictionary:
    var presets := ConfigFile.new()
    presets.load("res://export_presets.cfg")
    var found := {}
    for section: String in presets.get_sections():
        if presets.has_section_key(section,"exclude_filter"):
            found[presets.get_value(section,"name")] = Array(str(presets.get_value(section,"exclude_filter")).split(",",false)).map(func(filter: String) -> String: return filter.strip_edges())
    return found

func package_has_the_files() -> void:
    var filters := left_out()
    for device: String in DEVICES:
        for package: String in {"a phone":["Android"],"a touch browser":["Web","Web Offline"],"a PC":["Windows Desktop","macOS"],"a desktop browser":["Web","Web Offline"]}[device]:
            var missing := {}
            var count := 0
            for choice in Settings.CHOICES:
                for file in Switch.files(GraphicsProfile.resolve(choice,DEVICES[device][0],DEVICES[device][1])):
                    count += 1
                    if not ResourceLoader.exists(file) or filters[package].any(func(filter: String) -> bool: return file.trim_prefix("res://").matchn(filter)):
                        missing[file] = true
            check(count>12 and missing.is_empty(),"package_has_the_files: %s: the %s package has all %d that the profiles ask for, missing %s" % [device,package,count,missing.keys()])
    var of_pc := Switch.files(GraphicsProfile.resolve(&"balanced",false,false))
    for file: String in filters["Android"].filter(func(filter: String) -> bool: return filter.begins_with("art/")):
        check("res://"+file in of_pc,"package_has_the_files: the list of a PC knows of %s" % file)

# ---------------------------------------------------------------------------- the guard of «Авто», by its numbers

func guard_decides() -> void:
    for case: Array in [[23.0,&"balanced",&"mobile"],[22.1,&"balanced",&"mobile"],[22.0,&"balanced",&"balanced"],[21.0,&"balanced",&"balanced"],[8.3,&"mobile",&"mobile"],
        [23.0,&"ultra",&"ultra"],[500.0,&"ultra",&"ultra"],[500.0,&"mobile",&"mobile"]]: # «Высокий» is always the player's own
        var got := GraphicsProfile.guard(case[0],case[1])
        check(got==case[2],"guard: %.1f ms with %s: %s" % [case[0],case[1],got])

## A frame that waits for a slow screen is long, and the computer is idle. [Hz of the screen, cap of the engine, period]
func guard_and_slow_screens() -> void:
    for screen: Array in [[24.0,0,41.7],[30.0,0,33.3],[40.0,0,25.0],[48.0,0,20.8],[50.0,0,20.0],[59.94,0,16.7],[144.0,30,33.3],[144.0,48,20.8]]:
        var period: float = screen[2]
        var idle := GraphicsProfile.guard(Guard.at_60_hz(period*1.1,screen[0],screen[1]),&"balanced")
        var late := GraphicsProfile.guard(Guard.at_60_hz(period*2.0,screen[0],screen[1]),&"balanced")
        check(idle==&"balanced" and late==&"mobile","guard: %.0f Hz, cap %d: %.1f ms is a computer that waits, %.1f ms one that comes late" % [screen[0],screen[1],period*1.1,period*2.0])
    for screen: Array in [[60.0,0],[75.0,0],[120.0,0],[144.0,0],[0.0,0],[-1.0,0],[1.0,0],[19.0,0],[144.0,90]]: # under 20: the system does not know
        var at := func(ms: float) -> StringName: return GraphicsProfile.guard(Guard.at_60_hz(ms,screen[0],screen[1]),&"balanced")
        check(at.call(21.9)==&"balanced" and at.call(22.1)==&"mobile","guard: %.0f Hz, cap %d: the limit is 22 ms" % screen)

func guard_has_its_place() -> void:
    var none := PackedStringArray()
    check(Guard.wanted(none,none,false) and Guard.wanted(PackedStringArray(["--path","."]),PackedStringArray(["--touch","--gfx-disable=haze"]),false),"guard: it watches a PC")
    check(not Guard.wanted(none,none,true),"guard: not a phone, a tablet or a browser")
    for arg in ["--script","-s"]:
        check(not Guard.wanted(PackedStringArray([arg,"res://tools/perf/graphics_route.gd"]),none,false),"guard: not a test and not the stand of tools/perf (%s)" % arg)
    for arg in ["--gfx-profile=balanced","--gfx-profile=auto","--mobile-quality"]:
        check(not Guard.wanted(none,PackedStringArray([arg]),false),"guard: not with %s" % arg)

# ---------------------------------------------------------------------------- the running game

## Does not hang when nothing is on its way.
func settled() -> void:
    if game.graphics.busy:
        await game.graphics.settled

## The last request is in place, and a few frames more: what is freed with queue_free is gone.
func change(choice: StringName) -> void:
    game.apply_graphics(choice)
    await settled()
    await ticks(4)

## Everything that a profile may change, by node: shadow and range of what is drawn, lamps, sun, the view.
func looks() -> Dictionary:
    var seen := {}
    for g: GeometryInstance3D in game.find_children("*","GeometryInstance3D",true,false):
        seen[g.get_instance_id()] = [g.cast_shadow,g.visibility_range_begin,g.visibility_range_end,g.visibility_range_end_margin]
    for light: Light3D in game.find_children("*","Light3D",true,false):
        seen[light.get_instance_id()] = [light.shadow_enabled,light.get("spot_range")]
    var sun: DirectionalLight3D = game.day_night.sun
    seen["sun"] = [sun.directional_shadow_mode,sun.directional_shadow_split_1,sun.directional_shadow_max_distance]
    seen["view"] = [root.scaling_3d_mode,root.scaling_3d_scale,Engine.max_fps,game.flight_far,game.day_night.env.adjustment_enabled,root.msaa_3d]
    seen["lamps"] = [game.lamps.running_tail_pool,game.lamps.beam_energy,game.course.ground_material().specular_mode]
    return seen

## The batches of the trees and of the grass are made anew at every switch, and so are the halos and the beams.
func lasting() -> Dictionary:
    var seen := looks()
    for made: Node in [game.course.get_node("Forest"),game.course.get_node("Undergrowth"),game.vehicle_fx,game.atmosphere,game.light_beams]:
        if made != null:
            for g in made.find_children("*","GeometryInstance3D",true,false):
                seen.erase(g.get_instance_id())
    if game.halos != null:
        for entry: Dictionary in game.halos.entries:
            for g: Node in entry.nodes:
                seen.erase(g.get_instance_id())
    return seen

func differing(a: Dictionary, b: Dictionary) -> Array:
    return a.keys().filter(func(key: Variant) -> bool: return a[key]!=b.get(key)).map(func(key: Variant) -> String:
        return "%s %s -> %s" % [game.get_path_to(instance_from_id(key)) if key is int and is_instance_id_valid(key) else str(key),a[key],b.get(key)])

## Nodes, and the materials that something in the world wears.
func stock() -> Array:
    var worn := {}
    for g: GeometryInstance3D in game.find_children("*","GeometryInstance3D",true,false):
        if g.material_override != null:
            worn[g.material_override] = true
        if g is MeshInstance3D and g.mesh != null:
            for i in g.mesh.get_surface_count():
                worn[g.get_active_material(i)] = true
    return [int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),worn.size()]

## Without the few shaders that are kept on purpose, so that they are made once.
func resources() -> int:
    return int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))-game.graphics._made.size()

func in_force(settings: Array) -> bool:
    return settings.size()>4 and settings.all(func(s: Array) -> bool: return s[0].get(s[1])==s[2])

## The smooth edges that a profile has in this run.
func edges(of: Dictionary) -> Viewport.MSAA:
    return Viewport.MSAA_4X if of.id==&"ultra" and not phone and "--gfx-disable=msaa" not in OS.get_cmdline_user_args() else Viewport.MSAA_DISABLED

## Does the game look as its profile says: trees, grass, ground, water, halos, beams, haze, dust, shade of the van?
func wears(want: Dictionary) -> Array:
    var wrong: Array[String] = []
    var say := func(ok: bool, what: String) -> void:
        if not ok: wrong.append(what)
    say.call(game.graphics.profile==want and game._graphics_profile()==want and game.course.profile==want,"profile %s" % game.graphics.profile.id)
    say.call(game.course.get_node("Forest").detail==want.forest_detail and game.course.get_node("Forest").get_child_count()>100,"trees")
    var grass: Node3D = game.course.get_node("Undergrowth")
    say.call([grass.ratio,grass.to_m,grass.detail]==[want.grass_ratio,want.grass_to_m,want.forest_detail] and grass.get_child_count()>50,"grass")
    var ground: ShaderMaterial = game.winter.layers[0].mesh.surface_get_material(0)
    say.call(ground.shader.resource_path==("res://ground_surface_full.gdshader" if want.ground_detail else "res://ground_surface.gdshader") and game.ground_visuals._materials.size()==1,"ground")
    for id: StringName in [&"mill",&"stone"]:
        say.call(game.course.fords.mesh_of(id).material_override.shader.resource_path==("res://ford_water.gdshader" if want.water_detail else "res://ford_water_simple.gdshader"),"water "+id)
    say.call((game.halos!=null)==want.glow and (game.find_children("Halo_*","MeshInstance3D",true,false).size()>0)==want.glow,"halos")
    say.call((game.light_beams!=null)==want.beams,"beams")
    say.call(game.atmosphere.haze==want.haze and game.atmosphere.layers.size()==(4 if want.haze==GraphicsProfile.HAZE_LAYERS else 0),"haze")
    var dust: ShaderMaterial = game.vehicle_fx.dust.node.material_override
    say.call(game.vehicle_fx.dust.births.size()==want.dust_cap and game.vehicle_fx.exhaust.births.size()==want.exhaust_cap,"dust")
    say.call([dust.get_shader_parameter("life"),dust.get_shader_parameter("wide")]==[want.dust_life,want.puff_wide],"life or width of the dust")
    var shaded := 0
    for part: MeshInstance3D in game.body_art.find_children("*","MeshInstance3D",true,false):
        for i in part.mesh.get_surface_count() if part.mesh is ArrayMesh else 0:
            var material := part.get_active_material(i) as StandardMaterial3D
            # The colours of the cabin and of the sharks that ride in the van are paint.
            var paint: bool = part.owner!=game.body_art or (material!=null and material.resource_name=="cabin")
            if material!=null and part.mesh.surface_get_format(i)&Mesh.ARRAY_FORMAT_COLOR and material.vertex_color_use_as_albedo!=(want.van_shade or paint):
                shaded += 1
    say.call(shaded==0,"van shade or paint wrong on %d surfaces" % shaded)
    say.call(is_equal_approx(root.scaling_3d_scale,want.scale_3d) and is_equal_approx(game.day_night.sun.directional_shadow_max_distance,minf(want.shadow_m,35.0) if phone else want.shadow_m),"scale or shadow")
    say.call(root.msaa_3d==edges(want),"smooth edges")
    # A phone keeps these with every profile: another value is another shader of everything in sight.
    var spare: bool = phone or want.id==&"mobile"
    var beams: Array = game.lamps.beams+game.lamps.fog_beams
    say.call(game.day_night.sun.directional_shadow_mode==splits(want) and beams.any(func(b: SpotLight3D) -> bool: return b.shadow_enabled)!=spare,"splits of the sun or shadow of the headlamps")
    say.call((game.course.ground_material().specular_mode==BaseMaterial3D.SPECULAR_DISABLED)==phone,"specular of the earth")
    var panes := {}
    for van: Node in [game.car,game.garage,game.mountain_fleet]:
        for part: MeshInstance3D in van.find_children("*","MeshInstance3D",true,false):
            for i in part.mesh.get_surface_count() if part.mesh!=null else 0:
                var glass := part.get_active_material(i) as StandardMaterial3D
                if glass!=null and glass.resource_name.begins_with("Clear glazing"):
                    panes[glass] = glass.disable_receive_shadows
    say.call(panes.size()>=5 and panes.values().all(func(unshaded: bool) -> bool: return unshaded==phone),"shadow on the glass of the vans, %d panes" % panes.size())
    say.call(game.day_night.env.adjustment_enabled==(phone and want.id!=&"mobile"),"tone curve")
    say.call(MobileQuality.light==spare and game.flight_far==(300.0 if spare else 560.0),"props")
    say.call(Engine.max_fps==(60 if phone else 0),"frame cap %d" % Engine.max_fps)
    return wrong

func restore_original_ranges() -> void:
    await change(&"balanced")
    var before := lasting()
    var without: Array = before.keys().filter(func(key: Variant) -> bool: return key is int and before[key][0] is int and before[key][0]==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
    # What the hidden pictures before a switch are drawn with (graphics_rehearsal.gd) is what comes after it.
    var coming := MobileQuality.shader_settings(game,true)
    check(not in_force(coming),"rehearsal: «mobile» has other shaders")
    await change(&"mobile")
    check(in_force(coming),"rehearsal: and it is drawn beforehand with what it has then")
    coming = MobileQuality.shader_settings(game,false)
    var spare := lasting()
    var limited := 0
    var cut := 0
    for key: Variant in before:
        if key is int and before[key].size()==4:
            limited += int(before[key][2]==0.0 and spare[key][2]>0.0)
            cut += int(before[key][0]!=0 and spare[key][0]==0)
    check(limited>1000 and cut>300 and root.scaling_3d_scale<1.0,"restore_original_ranges: «mobile» limits %d props and takes the shadow from %d" % [limited,cut])
    # A prop that appears meanwhile, one that is gone, and the kit of a parked van that is changed.
    var late := MeshInstance3D.new()
    late.mesh = BoxMesh.new()
    game.add_child(late)
    MobileQuality.limit(late)
    # As the piles of gifts come and go.
    var pile := MeshInstance3D.new()
    pile.mesh = BoxMesh.new()
    game.add_child(pile)
    MobileQuality.limit_range(pile)
    var id := pile.get_instance_id()
    var known: bool = MobileQuality._props.has(id)
    pile.free()
    await process_frame
    await process_frame
    var next := MeshInstance3D.new()
    next.mesh = BoxMesh.new()
    game.add_child(next)
    MobileQuality.limit_range(next)
    check(known and not MobileQuality._props.has(id) and MobileQuality._props.has(next.get_instance_id()),"restore_original_ranges: a pile that is gone is forgotten when the next one comes")
    next.free()
    var gone: Node = game.hauls.find_children("*","MeshInstance3D",true,false)[0]
    before.erase(gone.get_instance_id())
    gone.free()
    var kit: Node3D = game.garage.slot_vis[1].art.get_node("FleetGear")
    var of_van: float = game.garage.slot_vis[1].art.find_children("*","MeshInstance3D",true,false)[0].visibility_range_end
    check(kit.find_children("*","MeshInstance3D",true,false).all(func(part: MeshInstance3D) -> bool: return part.visibility_range_end==of_van and part.cast_shadow==0) and of_van>130.0,
        "restore_original_ranges: the kit of a parked van is drawn as far as its van, %.0f m %s" % [of_van,kit.find_children("*","MeshInstance3D",true,false).map(func(part: MeshInstance3D) -> Array: return [part.visibility_range_end,part.cast_shadow])])
    check(late.visibility_range_end>0.0 and late.cast_shadow==0,"restore_original_ranges: a prop that appears later is limited too")
    await change(&"balanced")
    check(in_force(coming),"rehearsal: the way back too")
    var after := lasting()
    after.erase(late.get_instance_id())
    var wrong := differing(before,after)
    check(wrong.is_empty() and before.size()==after.size(),"restore_original_ranges: balanced again: %d nodes as they were, other are %s" % [before.size(),wrong.slice(0,5)])
    check(without.size()>500 and without.all(func(key: int) -> bool: return not is_instance_id_valid(key) or instance_from_id(key).cast_shadow==0),"restore_original_ranges: the %d without a shadow have none" % without.size())
    check(late.visibility_range_end==0.0 and late.cast_shadow==1 and MobileQuality._props.is_empty(),"restore_original_ranges: the late one is free again, nothing is remembered any more")
    late.free()

## What the ride is, in one list.
func ride() -> Array:
    var hauls: Node = game.hauls
    return [game.winter.enabled,game.day_night.enabled,game.flight.active,game.car.eight_by_eight_variant,game.mode,game.free_mode,game.camera_mode,
        hauls.hud().is_empty(),hauls.care(BOAT).integrity,game.trailer_rig.attached,game.bus.active(),game.bus.care.integrity,game.bus.sharks.seated().size(),
        game.garage.active_id,game.grime.level,game.best,game.stage]

func settle_in(place: String) -> void:
    match place:
        "in winter": game.winter.toggle()
        "at night": game.day_night.toggle()
        "in flight":
            game.flight.start()
        "in the ford with cargo":
            game.flight.stop()
            var rig: Node3D = game.trailer_rig
            var boat: RigidBody3D = rig.trailers[BOAT]
            var at := Vector2(468,62)
            game._teleport(Vector3(at.x,game.course.sample(at.x,at.y)+0.65,at.y),PI)
            await ticks(2)
            var yaw: float = car.global_rotation.y-PI
            boat.global_transform = Transform3D(Basis(Vector3.UP,yaw),car.global_position-Vector3(sin(yaw),0.0,cos(yaw))*(rig.LENGTHS[BOAT]+rig.hitch_offset().z))
            PhysicsServer3D.body_set_state(boat.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,boat.global_transform)
            rig._connect_hitch(boat)
            Input.action_press("Brakes")
        "on a lap with sharks":
            Input.action_release("Brakes")
            game.trailer_rig.detach()
            game._teleport(Vector3(0,game.course.sample(0,20)+0.65,20),PI)
            await ticks(30)
            car.freeze = true
            game.bus.seed = 10
            var stop: Dictionary = BusRoutes.STOPS.proseka
            car.global_transform = Transform3D(Basis(Vector3.UP,stop.yaw),Vector3(stop.park.x,game.course.sample(stop.park.x,stop.park.y)+0.41,stop.park.y))
            PhysicsServer3D.body_set_state(car.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,car.global_transform)
            car.linear_velocity = Vector3.ZERO
            car.angular_velocity = Vector3.ZERO
            for i in 1200:
                await physics_frame
                if i>10 and not game.bus.locked(): break
    await ticks(150)

## How many maps the shadow of the sun has: one on a phone that has started with «Экономный», with any graphics then.
func splits(of: Dictionary) -> DirectionalLight3D.ShadowMode:
    return DirectionalLight3D.SHADOW_ORTHOGONAL if phone else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if of.id==&"mobile" else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS

## What decides together which shaders the whole picture needs.
func pipeline(of: Dictionary) -> Array:
    return [of.scale_3d<1.0,splits(of),edges(of)]

## Five places, four switches in each. A picture without trees or grass would be seen by `watch`, and so would one that
## has something of the old graphics and something of the new: nobody has drawn its shaders beforehand.
func switch_twenty_times() -> void:
    await change(&"auto")
    var bare := [0]
    var torn := [0]
    var whole := [[],[]] # of the graphics before the switch and after it
    var watch := func() -> void:
        torn[0] += int(phone and is_equal_approx(root.scaling_3d_scale,1.0) and not game.day_night.env.adjustment_enabled)
        torn[0] += int([root.scaling_3d_scale<1.0,game.day_night.sun.directional_shadow_mode,root.msaa_3d] not in whole)
        bare[0] += int(game.course.get_node("Forest").get_child_count()==0 or game.course.get_node("Undergrowth").get_child_count()==0)
    whole.assign([pipeline(game.graphics.profile)])
    process_frame.connect(watch)
    var auto: Dictionary = GraphicsProfile.resolve(&"auto",phone,false)
    for place: String in ["in winter","at night","in flight","in the ford with cargo","on a lap with sharks"]:
        await settle_in(place)
        var was := ride()
        match place:
            "in flight": check(was[2],"switch_twenty_times: %s" % place)
            "in the ford with cargo": check(was[9]!=null and not was[7] and is_finite(game.course.water_y_at_contact(car.wheel_array[0].last_collision_point)),"switch_twenty_times: %s, %.0f %%" % [place,was[8]])
            "on a lap with sharks": check(was[10] and was[12]>0,"switch_twenty_times: %s, %d of them" % [place,was[12]])
        var counts := {}
        var wrong: Array = []
        for turn in 2:
            for choice: StringName in [&"mobile",&"ultra",&"balanced",&"auto"] if turn==0 else [&"ultra",&"auto"]:
                whole.assign([pipeline(game.graphics.profile),pipeline(GraphicsProfile.resolve(choice,phone,false))])
                await change(choice)
                wrong.append_array(wears(GraphicsProfile.resolve(choice,phone,false)))
                var id := String(game.graphics.profile.id)
                var now := stock()
                if place=="in winter" or place=="at night": # where nothing else comes and goes
                    now.append(resources())
                if counts.has(id) and counts[id]!=now:
                    wrong.append("%s: nodes, materials, resources %s -> %s" % [id,counts[id],now])
                counts[id] = now
        check(wrong.is_empty(),"switch_twenty_times: %s: each switch brings its own look and leaves nothing behind %s, wrong %s" % [place,counts,wrong.slice(0,6)])
        var now := ride()
        check(was==now,"switch_twenty_times: %s: the ride goes on as it was %s" % [place,"" if was==now else "%s -> %s" % [was,now]])
    process_frame.disconnect(watch)
    check(torn[0]==0,"switch_twenty_times: no frame with shaders that nobody has drawn beforehand (%d)" % torn[0])
    check(bare[0]==0,"switch_twenty_times: no frame without trees or grass (%d)" % bare[0])
    check(game.graphics._made.size()<=8 and game.graphics._made.all(func(r: Resource) -> bool: return r is Shader),"switch_twenty_times: only shaders are kept, %d" % game.graphics._made.size())
    check(game.graphics.profile==auto and not game.graphics.is_processing() and not game.graphics.is_physics_processing(),"switch_twenty_times: back in Auto, and nothing of it runs in a frame")
    car.freeze = false
    game.bus.leave()
    game.winter.toggle()
    game.day_night.toggle()
    await ticks(300)

func quick_requests_last_wins() -> void:
    await change(&"balanced")
    var told: Array = []
    var hear := func(choice: StringName, error: Error) -> void: told.append([choice,error])
    game.graphics.settled.connect(hear)
    for choice: StringName in [&"ultra",&"mobile",&"balanced",&"ultra"]:
        game.apply_graphics(choice)
    await process_frame
    await process_frame
    await process_frame
    game.apply_graphics(&"balanced") # in the middle of the first one
    game.apply_graphics(&"mobile")
    while game.graphics.busy:
        await process_frame
    await ticks(4)
    check(told==[[&"mobile",OK]] and wears(GraphicsProfile.resolve(&"mobile",phone,false)).is_empty() and game.graphics.choice==&"mobile","quick_requests_last_wins: %s is in place, told %s" % [game.graphics.choice,told])
    check(Settings.new(TEST_FILE).load_choice()==&"mobile","quick_requests_last_wins: and it is what the file says")
    game.graphics.settled.disconnect(hear)

func error_gives_back() -> void:
    await change(&"balanced")
    var before := lasting()
    var counts := stock()
    var saved := bytes(TEST_FILE)
    var told: Array = []
    var hear := func(choice: StringName, error: Error) -> void: told.append([choice,error])
    game.graphics.settled.connect(hear)
    var all: int = game.graphics.steps.size()
    for at: int in [0,4,all]: # the first step fails, one in the middle, the last
        game.graphics.steps.insert(at,func(to: Dictionary,_from: Dictionary) -> Error: return ERR_BUG if to.id==&"mobile" else OK)
        await change(&"mobile")
        var wrong := differing(before,lasting())+wears(GraphicsProfile.resolve(&"balanced",phone,false))
        check(told==[[&"mobile",ERR_BUG]] and wrong.is_empty() and counts==stock(),"error_gives_back: step %d fails: told %s, the former look is back %s, %s as %s" % [at,told,wrong.slice(0,5),stock(),counts])
        check(game.graphics.choice==&"balanced" and bytes(TEST_FILE)==saved,"error_gives_back: step %d fails: the choice and the file are the former ones" % at)
        game.graphics.steps.remove_at(at)
        told.clear()
    # The first of two is in place when the second fails: that one stays, and the file says so.
    var fail := func(to: Dictionary,_from: Dictionary) -> Error: return ERR_BUG if to.id==&"mobile" else OK
    game.graphics.steps.append(fail)
    game.apply_graphics(&"ultra")
    await ticks(2)
    game.apply_graphics(&"mobile")
    while game.graphics.busy:
        await process_frame
    check(told==[[&"mobile",ERR_BUG]] and game.graphics.profile.id==&"ultra" and game.graphics.choice==&"ultra" and Settings.new(TEST_FILE).load_choice()==&"ultra","error_gives_back: «Высокий» stays when «Экономный» after it fails, and is saved: %s" % Settings.new(TEST_FILE).load_choice())
    check(wears(GraphicsProfile.resolve(&"ultra",phone,false)).is_empty(),"error_gives_back: and looks like it, with its smooth edges: %s" % [wears(GraphicsProfile.resolve(&"ultra",phone,false))])
    game.graphics.steps.erase(fail)
    check(await game.graphics._load("res://art/no_such_picture.png")==null,"error_gives_back: a file that is not there is found out before anything is touched")
    game.graphics.settled.disconnect(hear)

func failed_save() -> void:
    await change(&"balanced")
    var file: String = game.graphics.settings.path
    game.graphics.settings.path = "user://no/such/folder/graphics.cfg"
    var said: Array[String] = []
    for choice: StringName in [&"ultra",&"mobile",&"balanced"]:
        game._notify("-")
        await change(choice)
        said.append(game.message.text)
        check(game.graphics.choice==choice and game.graphics.profile.id==choice,"failed_save: %s holds for this run" % choice)
    check("не сохранён" in said[0] and said[1]=="-" and said[2]=="-","failed_save: told once: %s" % [said])
    game.graphics.settings.path = file

## The maps and trees of a PC are not in the packages of a phone.
func a_phone_loads_nothing_of_a_pc() -> void:
    var loaded := {}
    for choice: StringName in [&"balanced",&"ultra",&"auto"]:
        await change(choice)
        for file: String in left_out()["Android"].filter(func(filter: String) -> bool: return filter.begins_with("art/")):
            if ResourceLoader.has_cached("res://"+file): loaded[file] = choice
    check(loaded.is_empty(),"package_has_the_files: with no choice a phone loads what its package lacks %s" % loaded)

## The kinds of shader that the whole game would be drawn with, as the warm-up tells them apart.
func variants() -> Array:
    var count := ShaderWarmup.new()
    count.add_tree(game)
    var keys := count._keys.keys()
    count.free()
    return keys

## A new lit shader holds the picture of a weak phone for more than two seconds. So no step between the graphics of a
## phone may bring one, nor show far props of which the phone has drawn nothing yet.
func a_phone_needs_no_new_shader() -> void:
    await change(&"mobile")
    for choice: StringName in [&"balanced",&"ultra",&"mobile",&"ultra",&"balanced",&"mobile"]:
        var from := String(game.graphics.profile.id)
        var known := variants()
        var before := lasting()
        await change(choice)
        var new := variants().filter(func(key: Variant) -> bool: return key not in known)
        check(known.size()>40 and new.is_empty(),"a_phone_needs_no_new_shader: %s -> %s: %d kinds of shader, new ones %d %s" % [from,choice,known.size(),new.size(),str(new.slice(0,2)).left(300)])
        var after := lasting()
        for free: String in ["sun","view"]: # the reach of the shadow and the 3D scale may change, and the tone curve with it
            check(before[free][0]==after[free][0] or free=="view","a_phone_needs_no_new_shader: %s -> %s: as many splits of the sun" % [from,choice])
            before.erase(free)
        var other := differing(before,after)
        check(other.is_empty(),"a_phone_needs_no_new_shader: %s -> %s: shadow, range and lamps of all %d as they were, other %d %s" % [from,choice,before.size(),other.size(),other.slice(0,2)])
    check(MobileQuality._props.is_empty(),"a_phone_needs_no_new_shader: a phone never gives props back, and remembers none")

func wrong_names_do_nothing() -> void:
    await change(&"balanced")
    var saved := bytes(TEST_FILE)
    for name: StringName in [&"",&"best",&"Mobile"]:
        game.graphics.request(name)
        await ticks(4)
        check(not game.graphics.busy and game.graphics.choice==&"balanced" and bytes(TEST_FILE)==saved,"wrong_names_do_nothing: «%s»" % name)
    await change(&"mobile")
    check(game.graphics.choice==&"mobile","wrong_names_do_nothing: and the next request is served")

## The menu asks and then waits: the answer must not have come before.
func the_answer_comes_later() -> void:
    await change(&"balanced")
    for choice: StringName in [&"balanced",&"ultra"]: # one that is there already, one that is not
        var told: Array = []
        var hear := func(what: StringName, error: Error) -> void: told.append([what,error])
        game.graphics.settled.connect(hear)
        game.apply_graphics(choice)
        check(told.is_empty() and game.graphics.busy,"the_answer_comes_later: %s: not before the request has returned" % choice)
        while game.graphics.busy:
            await process_frame
        check(told==[[choice,OK]],"the_answer_comes_later: %s: then once %s" % [choice,told])
        game.graphics.settled.disconnect(hear)

## The guard of «Авто» steps down for this run only.
func a_request_that_is_not_kept() -> void:
    await change(&"auto")
    var saved := bytes(TEST_FILE)
    var auto: StringName = game.graphics.profile.id
    game.graphics.request(&"ultra",false)
    await settled()
    check(game.graphics.profile.id==&"ultra" and game.graphics.choice==&"auto" and bytes(TEST_FILE)==saved,"a_request_that_is_not_kept: in force %s, chosen %s, the file as it was" % [game.graphics.profile.id,game.graphics.choice])
    await change(&"auto")
    check(game.graphics.profile.id==auto,"a_request_that_is_not_kept: «Авто» asked again is %s" % auto)

## A browser builds the shaders of the next start before the game is there, by what the game has left: the profile that the
## player's choice will mean then. What is for this run only changes the page that is open, and a phone not even that.
func the_page_knows_the_next_start() -> void:
    var said: Array[String] = []
    var former := WebShaders.page
    WebShaders.page = func(question: String) -> Variant:
        said.append(question)
        return 1
    var told := func(choice: StringName, keep: bool) -> Array:
        said.clear()
        game.graphics.request(choice,keep)
        await settled()
        return [said.filter(func(words: String) -> bool: return words.begins_with("choose")),said.filter(func(words: String) -> bool: return words.begins_with("remember"))]
    var start := String(Switch.resolve(&"auto").id)
    await change(&"auto")
    var other := &"balanced" if phone else &"mobile"
    var got: Array = await told.call(other,false)
    check(got==[[] if phone else ["choose('mobile')"],[]],"the_page_knows_the_next_start: a step of the guard is for this page only: %s" % [got])
    game.graphics.slow = true
    await told.call(&"ultra",true)
    got = await told.call(&"auto",true)
    check(got[1]==["remember('%s')" % start] and (phone or got[0]==["choose('mobile')"]),"the_page_knows_the_next_start: «Авто» on a slow computer is %s again at the next start: %s" % [start,got])
    game.graphics.slow = false
    got = await told.call(&"ultra",true)
    check(got==[[] if phone else ["choose('ultra')"],["remember('ultra')"]],"the_page_knows_the_next_start: a choice of the player is for both: %s" % [got])
    var file: String = game.graphics.settings.path
    game.graphics.settings.path = "user://no/such/folder/graphics.cfg"
    got = await told.call(other,true)
    check(got[1].is_empty(),"the_page_knows_the_next_start: a choice that could not be saved is not there at the next start: %s" % [got])
    game.graphics.settings.path = file
    game.graphics._told = false
    await change(&"balanced")
    said.clear()
    var light := MobileQuality.light
    var fresh := Switch.new()
    fresh.begin(file)
    check(said==["remember('%s')" % fresh.profile.id,"choose('%s')" % fresh.profile.id],"the_page_knows_the_next_start: each start says its own: %s" % [said])
    fresh.free()
    MobileQuality.light = light
    WebShaders.page = former

## The player's own request waits for its turn: nobody who asks for this run only may push it out.
func the_players_request_is_kept() -> void:
    await change(&"balanced")
    game.apply_graphics(&"ultra")
    game.graphics.request(&"mobile",false)
    await settled()
    check(game.graphics.choice==&"ultra" and game.graphics.profile.id==&"ultra" and Settings.new(TEST_FILE).load_choice()==&"ultra","the_players_request_is_kept: «Высокий» is in force and in the file, not %s" % game.graphics.profile.id)
    game.graphics.request(&"mobile",false) # the kept one has been served: it stands in nobody's way
    game.graphics.request(&"balanced",false)
    await settled()
    check(game.graphics.profile.id==&"balanced" and game.graphics.choice==&"ultra","the_players_request_is_kept: later requests for this run are served, the last one wins")

# ---------------------------------------------------------------------------- the guard of «Авто» at work

var clock := 0 # of the frames that the guard is fed with, in microseconds, long before those that the test itself has
var drawn := 0

## Seconds of such frames, all within one frame of the test. Stops when the guard asks. Returns the seconds it took.
func drive(guard: Node, seconds: float, frame_ms: float, seen := true) -> float:
    var from := clock
    while clock-from<seconds*1e6 and not game.graphics.busy:
        clock += int(frame_ms*1000.0)
        drawn += int(seen)
        guard.take(clock,drawn)
    return (clock-from)/1e6

## Such seconds too, but each `every`th frame takes `long_ms`.
func drive_unevenly(guard: Node, seconds: float, frame_ms: float, long_ms: float, every: int) -> void:
    var from := clock
    var n := 0
    while clock-from<seconds*1e6 and not game.graphics.busy:
        n += 1
        drive(guard,0.0001,long_ms if n%every==0 else frame_ms)

## The same guard, and the test says how fast the screen is.
class OnScreen extends Guard:
    var hz := 60.0
    func _screen_hz() -> float: return hz

class Warnings extends Logger:
    var heard := PackedStringArray()
    func _log_error(_function: String,_file: String,_line: int,code: String,rationale: String,_notify: bool,type: int,_traces: Array[ScriptBacktrace]) -> void:
        if type==ERROR_TYPE_WARNING:
            heard.append(rationale if rationale else code)

## A guard as the game makes it, in «Авто» and with the window in front. Feed it in the same frame. With `hz` it sees
## a screen of that rate: without a window there is none.
func new_guard(hz := 0.0) -> Node:
    var former := game.get_node_or_null("GraphicsGuard")
    if former!=null:
        former.free()
    game.graphics.slow = false
    await change(&"auto")
    if hz==0.0:
        game._guard_graphics()
    else:
        var made := OnScreen.new()
        made.name = "GraphicsGuard"
        made.hz = hz
        made.setup(game.graphics,game._notify)
        game.add_child(made)
    var guard: Node = game.get_node("GraphicsGuard")
    guard.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
    clock = -2000000000
    return guard

func guard_steps_down() -> void:
    check(game.get_node_or_null("GraphicsGuard")==null,"guard: a game that a test starts has none")
    if phone:
        return
    var saved := PackedByteArray()
    var guard := await new_guard()
    saved = bytes(TEST_FILE)
    check(guard.is_processing(),"guard: in «Авто» it watches")
    drive(guard,60.0,16.7)
    check(not game.graphics.busy and guard.is_processing(),"guard: a minute at 60 Hz: it goes on watching and does nothing")
    # Warm-up: 15 s that were really drawn, then two bad looks of 10 s.
    guard = await new_guard()
    drive(guard,40.0,30.0,false)
    check(not game.graphics.busy,"guard: what is not drawn is no warm-up")
    var took := drive(guard,60.0,30.0)
    check(game.graphics.busy and took>34.9 and took<35.3,"guard: 30 ms: it asks after 15 s and twice 10 s (%.1f)" % took)
    check(not guard.is_processing(),"guard: and then it has done its work")
    game._notify("-")
    await settled()
    check(game.graphics.choice==&"auto" and wears(GraphicsProfile.resolve(&"mobile",false,false)).is_empty() and bytes(TEST_FILE)==saved,"guard: «Экономный» is in force, the choice is «Авто», the file is as it was")
    check(game.message.text==Guard.WORDS and "Экономный" in Guard.WORDS,"guard: it says so: %s" % game.message.text)
    await key(KEY_COMMA)
    check("сейчас: Экономный" in game.graphics_menu.note(0),"guard: and so does the menu: %s" % game.graphics_menu.note(0))
    await key(KEY_ESCAPE)
    # The same run: what the player chooses holds, and «Авто» has learned.
    game._notify("-")
    for choice: StringName in [&"auto",&"ultra",&"balanced",&"auto"]:
        await change(choice)
        check(game.graphics.choice==choice and game.graphics.profile.id==(&"mobile" if choice==&"auto" else choice) and not guard.is_processing(),"guard: afterwards %s is %s" % [choice,game.graphics.profile.id])
        if choice==&"ultra":
            await key(KEY_COMMA)
            check("будет: Экономный" in game.graphics_menu.note(0),"guard: the menu tells what «Авто» would be now: %s" % game.graphics_menu.note(0))
            await key(KEY_ESCAPE)
    check(game.message.text=="-","guard: one notice in a run")

func guard_looks_again() -> void:
    var breaks := {"the window out of focus":func(guard: Node) -> void:
            guard.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
            check(not guard.is_processing(),"guard: it rests while the window is not in front")
            guard.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN),
        "a pause":func(guard: Node) -> void:
            guard.notification(Node.NOTIFICATION_PAUSED)
            guard.notification(Node.NOTIFICATION_UNPAUSED),
        "a hidden window":func(guard: Node) -> void: drive(guard,0.1,30.0,false),
        "another graphics":func(_guard: Node) -> void: game.graphics.settled.emit(&"auto",OK)}
    # In the second look, and between the two: the next one is the first again.
    for what: String in breaks:
        for after: float in [34.0,25.05] if what=="a pause" else [34.0]:
            var guard := await new_guard()
            drive(guard,after,30.0)
            breaks[what].call(guard)
            check(guard.is_processing(),"guard: %s is over, it watches again" % what)
            drive(guard,19.5,30.0)
            check(not game.graphics.busy,"guard: after %s at %.0f s it looks twice for 10 s anew" % [what,after])
            drive(guard,1.0,30.0)
            check(game.graphics.busy,"guard: and then it asks")
            await settled()
    # A fast computer compiles the shaders of its first night, or another program takes its turn.
    var guard := await new_guard()
    drive(guard,16.0,16.7)
    drive(guard,2.4,80.0)
    drive(guard,40.0,16.7)
    check(not game.graphics.busy,"guard: thirty frames of 80 ms in one look do nothing")
    guard = await new_guard()
    drive(guard,15.03,16.7) # to the end of the warm-up: what follows is one look each
    for i in 3:
        drive(guard,10.02,30.0)
        drive(guard,10.02,16.7)
    check(not game.graphics.busy,"guard: nor do bad looks with good ones between them")
    drive(guard,21.0,30.0)
    check(game.graphics.busy,"guard: two in a row do")
    await settled()
    # The hidden night of graphics_rehearsal.gd makes the frames longer, on a slow computer for more than the warm-up.
    guard = await new_guard()
    drive(guard,30.0,30.0)
    Rehearsal.latest = clock
    drive(guard,24.5,30.0)
    check(not game.graphics.busy,"guard: the look beside a hidden picture does not count, and it looks twice anew")
    drive(guard,1.0,30.0)
    check(game.graphics.busy,"guard: and then it asks")
    Rehearsal.latest = 0
    await settled()
    # One long frame is a load; a computer that has only such frames needs help more than any other.
    guard = await new_guard()
    drive(guard,16.0,16.7)
    for i in 4:
        drive(guard,3.0,3000.0)
        drive(guard,9.5,16.7)
    check(not game.graphics.busy,"guard: one frame of 3 s among fast ones does nothing, look after look")
    drive(guard,60.0,300.0)
    check(game.graphics.busy,"guard: frames of 300 ms all the time do")
    await settled()

## What the numbers of guard_and_slow_screens are fed with: the frames, the screen, the cap and the clock.
func guard_is_wired() -> void:
    for every: int in [25,15]: # 4 % of the frames, and 6.7 %
        var mixed := await new_guard()
        drive(mixed,16.0,16.7)
        drive_unevenly(mixed,40.0,16.7,50.0,every)
        check(game.graphics.busy==(every==15),"guard: one frame of 50 ms in %d: it asks %s" % [every,game.graphics.busy])
        await settled()
    for case: Array in [[60.0,30],[30.0,0]]: # [Hz of the screen, cap of the engine]
        var guard := await new_guard(case[0])
        Engine.max_fps = case[1]
        drive(guard,60.0,33.4)
        var idle: bool = not game.graphics.busy
        drive(guard,40.0,66.8)
        Engine.max_fps = 0
        check(idle and game.graphics.busy,"guard: %.0f Hz, cap %d: 33 ms do nothing (%s), 67 ms do (%s)" % [case[0],case[1],idle,game.graphics.busy])
        await settled()
    var guard := await new_guard(1.0)
    drive(guard,36.0,30.0)
    check(game.graphics.busy,"guard: a system that reports 1 Hz does not know: 30 ms are too much")
    await settled()
    guard = await new_guard(60.0)
    drive(guard,30.0,30.0)
    guard.hz = 75.0
    drive(guard,24.5,30.0)
    check(not game.graphics.busy,"guard: another screen in the second look: that one does not count, and two more are needed")
    drive(guard,1.0,30.0)
    check(game.graphics.busy,"guard: and then it asks")
    await settled()
    # Not fed by the test: the engine calls it.
    guard = await new_guard()
    drive(guard,0.01,16.7)
    for i in 5:
        await process_frame
    check(absi(Time.get_ticks_usec()-guard._last)<5000000 and absi(Engine.get_frames_drawn()-guard._drawn)<=1,"guard: each frame of the game goes to it, with the clock and the count of what was drawn")

func guard_and_the_player() -> void:
    var guard := await new_guard()
    await change(&"ultra")
    check(not guard.is_processing(),"guard: nothing runs in a frame while the player's own choice is in force")
    await change(&"auto")
    check(guard.is_processing(),"guard: with «Авто» it watches again")
    # The player asks in the same frame, after the guard and before it.
    for choice: StringName in [&"balanced",&"mobile",&"auto"]:
        guard = await new_guard()
        game._notify("-")
        drive(guard,40.0,30.0)
        game.apply_graphics(choice)
        await settled()
        check(game.graphics.choice==choice and Settings.new(TEST_FILE).load_choice()==choice and game.graphics.profile.id==(&"balanced" if choice==&"balanced" else &"mobile"),"guard: in the same frame the player chooses %s after it: %s is in force" % [choice,game.graphics.profile.id])
        check((game.message.text==Guard.WORDS)==(choice==&"auto"),"guard: it speaks of its own work only (%s: %s)" % [choice,game.message.text])
    guard = await new_guard()
    drive(guard,34.0,30.0)
    game.apply_graphics(&"ultra")
    for i in 400:
        clock += 30000
        drawn += 1
        guard.take(clock,drawn)
    await settled()
    check(game.graphics.choice==&"ultra" and game.graphics.profile.id==&"ultra" and not game.graphics.slow,"guard: a switch of the player is on its way: it does not ask")
    # A step fails: the former graphics stay, and it does not try again.
    guard = await new_guard()
    game._notify("-")
    var fail := func(to: Dictionary,_from: Dictionary) -> Error: return ERR_BUG if to.id==&"mobile" else OK
    var warnings := Warnings.new()
    OS.add_logger(warnings)
    game.graphics.steps.append(fail)
    drive(guard,40.0,30.0)
    await settled()
    game.graphics.steps.erase(fail)
    OS.remove_logger(warnings)
    check(game.graphics.profile.id==&"balanced" and game.graphics.choice==&"auto" and game.message.text=="-" and not guard.is_processing(),"guard: a switch that fails: «Сбалансированный» stays, no notice, no second try")
    check(warnings.heard.size()==1 and "mobile" in warnings.heard[0] and error_string(ERR_BUG) in warnings.heard[0],"guard: and the log tells why: %s" % [warnings.heard])
    # It steps down while the player reads the menu: the menu says why it does not answer.
    guard = await new_guard()
    await key(KEY_COMMA)
    var shown: Control = game.graphics_menu
    var said: Array[String] = []
    var look := func() -> void: said.append(shown.words())
    shown.draw.connect(look)
    await process_frame
    said.clear()
    guard.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
    drive(guard,40.0,30.0)
    await process_frame
    await process_frame
    check(game.graphics.busy and "Меняю графику…" in said,"guard: the open menu is drawn anew when it begins: %s" % [said])
    await settled()
    await process_frame
    check(open() and said[-1]!="Меняю графику…" and "сейчас: Экономный" in shown.note(0),"guard: and when it is done; it stays open")
    shown.draw.disconnect(look)
    await key(KEY_ESCAPE)
    guard.free()
    game.graphics.slow = false
    await change(&"auto")

# ---------------------------------------------------------------------------- the menu «Графика»

## What comes through to the game: a key or a touch that the menu takes is not among it.
class Ear extends Node:
    var heard: Array[InputEvent] = []
    func _unhandled_input(event: InputEvent) -> void: heard.append(event)
    func count(action: StringName) -> int: return heard.filter(func(e: InputEvent) -> bool: return e.is_action_pressed(action)).size()

var ear := Ear.new()

func send(event: InputEvent) -> void:
    Input.parse_input_event(event) # as from the system: the actions change, and the event goes through the tree
    await ticks(3)

func key_is(code: Key, down: bool, echo := false) -> void:
    var e := InputEventKey.new()
    e.physical_keycode = code
    e.keycode = code
    e.pressed = down
    e.echo = echo
    await send(e)

func key(code: Key) -> void:
    await key_is(code,true)
    await key_is(code,false)

## `at` in the units of the HUD.
func mouse(at: Vector2, down: bool, button := MOUSE_BUTTON_LEFT) -> void:
    var e := InputEventMouseButton.new()
    e.button_index = button
    e.pressed = down
    e.factor = 1.0
    e.position = root.get_final_transform()*at
    await send(e)

func click(at: Vector2) -> void:
    await mouse(at,true)
    await mouse(at,false)

func open() -> bool:
    return game.graphics_menu!=null and game.graphics_menu.visible

func view() -> Array:
    return [game.camera_mode,game.orbit_yaw,game.orbit_pitch,game.zoom_factor,game.camera_mouse_button]

func menu() -> void:
    game.can_fullscreen = false # no key of this test may ever take the whole screen of a window
    root.add_child(ear)
    if game.full_map:
        game._show_map(false)
    await change(&"balanced")
    await menu_opens()
    await menu_keys()
    await menu_mouse()
    await menu_busy()
    await menu_error()
    await menu_says_what_auto_is()
    await menu_says_what_waits()
    ear.queue_free()

func menu_opens() -> void:
    check(game.graphics_menu==null and game.find_children("*","Control",true,false).all(func(c: Control) -> bool: return c.get_script()!=Menu),"menu_opens: nothing of it exists before the first opening")
    await key_is(KEY_W,true)
    await key_is(KEY_D,true)
    for i in 600: # until it rolls: a standing van is braked by the menu
        await physics_frame
        if i>20 and car.linear_velocity.length()>2.0: break
    check(car.throttle_input>0.5 and car.steering_input<-0.1,"menu_opens: the van drives and steers before (%.2f, %.2f)" % [car.throttle_input,car.steering_input])
    var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
    await key(KEY_COMMA)
    check(open() and int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))==nodes+1,"menu_opens: «,» opens it, one node")
    if not open():
        return
    var shown: Control = game.graphics_menu
    check(car.throttle_input==0.0 and not Input.is_action_pressed("Throttle") and not Input.is_action_pressed("Steer Right"),"menu_opens: the pedals and the wheel are let go (%.2f)" % car.throttle_input)
    await key_is(KEY_W,true,true)
    await ticks(40)
    check(car.throttle_input==0.0 and absf(car.steering_input)<0.01 and car.brake_input==0.0 and car.linear_velocity.length()>1.0,"menu_opens: and stay so with the keys held down, the van rolls on (%.2f, %.2f, %.1f m/s)" % [car.throttle_input,car.steering_input,car.linear_velocity.length()])
    check(shown.picked==&"balanced" and not shown.is_processing() and not shown.is_physics_processing(),"menu_opens: the choice in force is marked, and nothing runs in a frame")
    await key(KEY_COMMA)
    await ticks(20)
    check(not open() and not shown.is_processing_input(),"menu_opens: «,» closes it, and it hears nothing any more")
    check(car.throttle_input==0.0,"menu_opens: a key that is still held gives no gas by itself")
    await key_is(KEY_W,false)
    await key_is(KEY_D,false)
    await key_is(KEY_W,true)
    check(car.throttle_input>0.5,"menu_opens: pressed again it does")
    await key_is(KEY_W,false)
    # The map and the menu take turns.
    await key(KEY_K)
    await key(KEY_COMMA)
    check(open() and not game.full_map and not game.map_popup.visible,"menu_opens: it takes the place of the map")
    await key(KEY_K)
    check(not open() and game.full_map and game.map_page==0,"menu_opens: and the map takes the place of the menu")
    for i in 3:
        await key(KEY_K)
    check(not game.full_map,"menu_opens: the map is closed")
    # The finish of a run is not hidden behind the menu.
    var passed: float = game.run.elapsed
    game.run.elapsed = 9999.0 # no record
    await key(KEY_COMMA)
    var was_open := open()
    game._announce_finish()
    await ticks(3)
    check(was_open and not open() and game.finish_panel.visible,"menu_opens: the finish of a run closes it")
    game.finish_panel.hide()
    game.run.elapsed = passed
    if open():
        await key(KEY_COMMA)

func menu_keys() -> void:
    await change(&"balanced")
    var saved := bytes(TEST_FILE)
    await key(KEY_COMMA)
    var shown: Control = game.graphics_menu
    var seen: Array[StringName] = []
    for i in 4:
        await key(KEY_UP)
        seen.append(shown.picked)
    for i in 4:
        await key(KEY_DOWN)
        seen.append(shown.picked)
    check(seen==[&"mobile",&"auto",&"auto",&"auto",&"mobile",&"balanced",&"ultra",&"ultra"],"menu_keys: the arrows choose and stop at the ends %s" % [seen])
    await key(KEY_ESCAPE)
    check(not open() and game.graphics.choice==&"balanced" and game.graphics.profile.id==&"balanced" and not game.graphics.busy and bytes(TEST_FILE)==saved,"menu_keys: Esc changes nothing, neither the choice nor the file")
    await key(KEY_COMMA)
    check(shown.picked==&"balanced","menu_keys: what was left without «Применить» is forgotten")
    await key(KEY_DOWN)
    ear.heard.clear()
    await key(KEY_ENTER)
    while game.graphics.busy:
        await process_frame
    await ticks(4)
    check(game.graphics.choice==&"ultra" and wears(GraphicsProfile.resolve(&"ultra",phone,false)).is_empty() and Settings.new(TEST_FILE).load_choice()==&"ultra","menu_keys: Enter applies «Высокий», and the file says it")
    check(not open(),"menu_keys: in place, the menu closes itself")
    check(ear.count(&"toggle_fullscreen")==0 and root.mode!=Window.MODE_FULLSCREEN,"menu_keys: Enter never reaches the full screen")
    await key(KEY_COMMA)
    await key(KEY_KP_ENTER) # nothing new: it is there at once
    check(not open() and not game.graphics.busy and ear.count(&"toggle_fullscreen")==0,"menu_keys: the same choice again closes at once, with the other Enter too")
    # «Авто» and what it stands for here are the same graphics: `settled` comes before the request returns.
    await change(&"auto")
    var same: StringName = game.graphics.profile.id
    await key(KEY_COMMA)
    shown._pick(same)
    await key(KEY_ENTER)
    check(not open() and game.graphics.choice==same and not game.graphics.busy and Settings.new(TEST_FILE).load_choice()==same,"menu_keys: from «Авто» to %s, which is the same here: saved, and the menu closes at once" % same)
    await key(KEY_ENTER)
    check(ear.count(&"toggle_fullscreen")==1,"menu_keys: with the menu closed Enter is the key of the full screen again")
    await key(KEY_COMMA)
    await key(KEY_F11)
    check(ear.count(&"toggle_fullscreen")==2 and open(),"menu_keys: F11 stays one in the menu")
    await key(KEY_ESCAPE)

func menu_mouse() -> void:
    await change(&"balanced")
    await key(KEY_COMMA)
    var shown: Control = game.graphics_menu
    var before := view()
    for at: Vector2 in [Vector2(480,120),Vector2(60,300)]: # on the menu and beside it
        await mouse(at,true)
        var e := InputEventMouseMotion.new()
        e.position = root.get_final_transform()*(at+Vector2(0,20))
        e.relative = Vector2(90,20)
        e.button_mask = MOUSE_BUTTON_MASK_LEFT
        await send(e)
        await mouse(Vector2(480,120),false)
        await mouse(at,true,MOUSE_BUTTON_WHEEL_UP)
        await mouse(at,false,MOUSE_BUTTON_WHEEL_UP)
    await key(KEY_EQUAL)
    check(open() and view()==before,"menu_mouse: dragging and the wheel do not reach the camera %s %s" % [before,view()])
    await click(shown.row(0).get_center())
    check(shown.picked==&"auto","menu_mouse: a click picks «Авто»")
    await click(Menu.CANCEL.get_center())
    check(not open() and game.graphics.choice==&"balanced","menu_mouse: «Отмена» changes nothing")
    await key(KEY_COMMA)
    await click(shown.row(1).get_center())
    await mouse(Menu.APPLY.get_center(),true)
    await mouse(Menu.CANCEL.get_center(),false)
    check(open() and not game.graphics.busy,"menu_mouse: a button that the mouse leaves before it is let go does nothing")
    await click(Vector2(60,300))
    check(not open() and game.graphics.choice==&"balanced","menu_mouse: a click beside the menu is «Отмена»")
    await key(KEY_COMMA)
    await click(shown.row(1).get_center())
    await click(Menu.APPLY.get_center())
    while game.graphics.busy:
        await process_frame
    await ticks(4)
    check(not open() and game.graphics.choice==&"mobile" and wears(GraphicsProfile.resolve(&"mobile",phone,false)).is_empty(),"menu_mouse: «Применить» brings «Экономный»")

func menu_busy() -> void:
    await change(&"balanced")
    var told: Array = []
    var hear := func(choice: StringName, error: Error) -> void: told.append([choice,error])
    game.graphics.settled.connect(hear)
    await key(KEY_COMMA)
    var shown: Control = game.graphics_menu
    var idle: String = shown.words()
    var hold := [true]
    game.graphics.steps.insert(0,func(_to: Dictionary,_from: Dictionary) -> Error: # a switch that takes its time
        while hold[0]:
            await process_frame
        return OK)
    await click(shown.row(3).get_center())
    await key(KEY_ENTER)
    check(open() and game.graphics.busy and "Меняю" in shown.words() and shown.words()!=idle,"menu_busy: while a switch runs the menu says so: %s" % shown.words())
    await key(KEY_UP)
    await click(shown.row(0).get_center())
    await key(KEY_ENTER)
    await click(Menu.APPLY.get_center())
    check(shown.picked==&"ultra" and game.graphics._next==&"","menu_busy: no other choice and no second «Применить» meanwhile")
    await key(KEY_ESCAPE)
    check(not open() and game.graphics.busy,"menu_busy: it can be closed, the switch goes on")
    await key(KEY_COMMA)
    check(shown.picked==&"ultra" and "Меняю" in shown.words(),"menu_busy: opened again it still says what is on its way")
    hold[0] = false
    while game.graphics.busy:
        await process_frame
    await ticks(4)
    check(told==[[&"ultra",OK]] and not open() and game.graphics.profile.id==&"ultra","menu_busy: one request, one switch %s" % [told])
    game.graphics.steps.remove_at(0)
    # Somebody else changes the graphics while the player reads: the menu stays and shows what is in force.
    await key(KEY_COMMA)
    await change(&"balanced")
    check(open() and shown.words()==idle,"menu_busy: a switch that the player has not asked for does not close it")
    await key(KEY_ESCAPE)
    game.graphics.settled.disconnect(hear)

func menu_error() -> void:
    await change(&"balanced")
    await key(KEY_COMMA)
    var shown: Control = game.graphics_menu
    game.graphics.steps.append(func(to: Dictionary,_from: Dictionary) -> Error: return ERR_BUG if to.id==&"ultra" else OK)
    await key(KEY_DOWN)
    await key(KEY_ENTER)
    while game.graphics.busy:
        await process_frame
    await ticks(4)
    check(open() and "прежней" in shown.words() and game.graphics.choice==&"balanced","menu_error: a switch that fails: %s" % shown.words())
    await key(KEY_DOWN)
    await key(KEY_UP)
    check("прежней" not in shown.words(),"menu_error: and the next choice makes it forgotten")
    await key(KEY_DOWN)
    await key(KEY_ENTER)
    await key(KEY_ESCAPE)
    game._notify("-")
    while game.graphics.busy:
        await process_frame
    await ticks(4)
    check(not open() and "прежней" in game.message.text,"menu_error: told in the game when the menu is closed: %s" % game.message.text)
    game.graphics.steps.pop_back()
    # The choice cannot be written: it holds for this run, one notice, and the menu is not over it.
    var file: String = game.graphics.settings.path
    game.graphics.settings.path = "user://no/such/folder/graphics.cfg"
    game.graphics._told = false
    await key(KEY_COMMA)
    await key(KEY_UP)
    await key(KEY_ENTER)
    while game.graphics.busy:
        await process_frame
    await ticks(4)
    check(not open() and game.graphics.choice==&"mobile" and "не сохранён" in game.message.text and game.message.visible,"menu_error: a failed save: «Экономный» holds, and the notice can be read: %s" % game.message.text)
    game.graphics.settings.path = file
    game.graphics._told = false # for failed_save

func menu_says_what_auto_is() -> void:
    var here := "Экономный" if phone else "Сбалансированный"
    for choice: StringName in [&"ultra",&"auto"]:
        await change(choice)
        await key(KEY_COMMA)
        var note: String = game.graphics_menu.note(0)
        check((("сейчас: " if choice==&"auto" else "будет: ")+here) in note,"menu_says_what_auto_is: with %s: %s" % [choice,note])
        await key(KEY_ESCAPE)

## A phone changes the number of maps of the sun's shadow only with a new start, and says so while such a choice is picked.
func menu_says_what_waits() -> void:
    await change(&"auto")
    await key(KEY_COMMA)
    var shown: Control = game.graphics_menu
    var waiting := func() -> Array:
        return Settings.CHOICES.filter(func(choice: StringName) -> bool:
            shown._pick(choice)
            return shown.words()==Menu.LATER_SHADOWS)
    var said: Array = waiting.call()
    check(said==([&"balanced",&"ultra"] if phone else []),"menu_says_what_waits: started with «Авто»: %s" % [said])
    await key(KEY_ESCAPE)
    await change(&"ultra")
    await key(KEY_COMMA)
    check((shown.words()==Menu.LATER_SHADOWS)==phone,"menu_says_what_waits: and still, when «Высокий» is in force: %s" % shown.words())
    var sun: DirectionalLight3D = game.day_night.sun
    var maps := sun.directional_shadow_mode
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
    said = waiting.call()
    check(said==([&"auto",&"mobile"] if phone else []),"menu_says_what_waits: a phone that has started with «Высокий»: %s" % [said])
    sun.directional_shadow_mode = maps
    await key(KEY_ESCAPE)

## Every row on every device, in the font it is drawn with.
func menu_words_fit() -> void:
    var font := ThemeDB.fallback_font
    var width := func(words: String, size: int) -> float: return font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
    for device: String in DEVICES:
        var notes: Array[String] = Menu.notes(DEVICES[device][0],DEVICES[device][1])
        check(notes.size()==4 and notes.all(func(note: String) -> bool: return width.call(note,Menu.NOTE_FONT)<=Menu.ROOM),"menu_words_fit: %s: %s" % [device,notes])
        check(notes.all(func(note: String) -> bool: return not ["вод","оре","луч","пыл"].any(func(part: String) -> bool: return part in note.to_lower())),"menu_words_fit: %s: no word of water, halos, beams or dust" % device)
        check(DEVICES[device][0]==("греет" in notes[2]) and ("медленнее" in notes[2]),"menu_words_fit: %s: «Сбалансированный» says what it costs" % device)
        var b := GraphicsProfile.resolve(&"balanced",DEVICES[device][0],DEVICES[device][1])
        var u := GraphicsProfile.resolve(&"ultra",DEVICES[device][0],DEVICES[device][1])
        check(("трава" in notes[3])==(u.grass_ratio>b.grass_ratio) and ("ени" in notes[3])==(u.shadow_m>b.shadow_m),"menu_words_fit: %s: «Высокий» promises only what it brings" % device)
    check(width.call(Menu.LATER_SHADOWS,Menu.WORDS_FONT)<=Menu.ROWS.size.x-6.0,"menu_words_fit: the line over the buttons: %.0f" % width.call(Menu.LATER_SHADOWS,Menu.WORDS_FONT))
    for choice in Settings.CHOICES:
        check(width.call(Menu.NAMES[choice],Menu.NAME_FONT)+width.call(Menu.IN_FORCE,Menu.NOTE_FONT)+20.0<=Menu.ROOM,"menu_words_fit: %s and its mark" % Menu.NAMES[choice])
        check(width.call(Menu.notes(true,false)[0]+Menu.NOW+Menu.NAMES[choice],Menu.NOTE_FONT)<=Menu.ROOM,"menu_words_fit: «Авто» as %s" % Menu.NAMES[choice])

# ---------------------------------------------------------------------------- two labels that were too long

## The speed panel ends with the tach, 133 units right of where the words over it begin.
const TIMER_ROOM := 133.0

## Brings out every text of the speed panel and measures it, and the button of the engines too.
func labels_fit() -> void:
    var timer: Label = game.timer
    var flight: Node = game.flight
    var seen := {}
    var take := func() -> void:
        game._process(0.0)
        seen[timer.text] = timer.get_theme_font("font").get_string_size(timer.text,HORIZONTAL_ALIGNMENT_LEFT,-1,timer.get_theme_font_size("font_size")).x
    var variant: int = car.eight_by_eight_variant
    # 16:9, 20:9, 4:3. Today the stretch keeps 960x540 for all three and the numbers are the same: it would bite
    # if the HUD ever followed the shape of the screen.
    for window: Vector2i in [Vector2i(960,540),Vector2i(1200,540),Vector2i(1024,768)]:
        root.size = window
        await process_frame
        for i: int in [-1,0,1]:
            car.eight_by_eight_variant = i
            take.call()
            flight.active = true
            take.call()
            for state: String in ["landing","engine_cut","drop_flare"]:
                flight.set(state,true)
                take.call()
                flight.set(state,false)
            flight.active = false
        car.eight_by_eight_variant = variant
        var blend: float = game.drift.blend
        game.drift.active = true
        for b: float in [0.5,1.0]:
            game.drift.blend = b
            take.call()
        game.drift.active = false
        game.drift.blend = blend
        game.free_mode = false
        take.call()
        var passed: float = game.run.elapsed
        game.run.elapsed = 5999.99
        take.call()
        game.run.elapsed = passed
        game.practice = true
        take.call()
        game.practice = false
        game.free_mode = true
        take.call()
        var long := seen.keys().filter(func(words: String) -> bool: return seen[words]>TIMER_ROOM)
        check(long.is_empty() and timer.position.x+TIMER_ROOM<=timer.get_parent().size.x-8.0,"labels_fit: %s: %d texts of the speed panel, widest %.0f of %.0f, too long %s" % [window,seen.size(),seen.values().max(),TIMER_ROOM,long])
        var wide: Array[String] = []
        for b: TouchScreenButton in game.find_children("*","TouchScreenButton",true,false):
            var label := b.get_child(1) as Label
            if label.get_minimum_size().x>b.shape.size.x-4.0 or label.get_minimum_size().y>b.shape.size.y:
                wide.append("%s %s" % [label.text,label.get_minimum_size()])
        check(wide.is_empty(),"labels_fit: %s: every button holds its word, among them «%s», too long %s" % [window,game.flight_cut_button.get_child(1).text.replace("\n"," "),wide])
    root.size = Vector2i(960,540)
    # A text that is added to lab.gd later has to be brought out above too.
    var literal := RegEx.create_from_string("\"([А-ЯЁ][А-ЯЁ \\-]+)\"")
    var unseen: Array[String] = []
    for line in FileAccess.get_file_as_string("res://lab.gd").split("\n"):
        if "timer.text" in line:
            for found in literal.search_all(line):
                if not seen.has(found.get_string(1)):
                    unseen.append(found.get_string(1))
    check(unseen.is_empty() and seen.size()>=10,"labels_fit: all the words of the speed panel were measured %s, missed %s" % [seen.keys(),unseen])
    for words in game.find_children("*","Label",true,false):
        if words.position.y>=500.0 and words.get_parent() is CanvasLayer:
            check(words.position.x+words.get_minimum_size().x<=948.0,"labels_fit: the line of keys at %.0f ends inside the screen (%.0f)" % [words.position.y,words.position.x+words.get_minimum_size().x])

## The player goes to another window while the game is still loading: it has nothing to let go of yet.
func focus_lost_before_the_start() -> void:
    var errors := Errors.new()
    var early := not InputMap.has_action("Throttle")
    OS.add_logger(errors)
    game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    OS.remove_logger(errors)
    check(early and errors.seen.is_empty(),"focus_lost_before_the_start: %d errors %s" % [errors.seen.size(),errors.seen.slice(0,2)])

func in_the_game() -> void:
    var words := {}
    for file: String in OTHERS:
        write(file,"[driving]\nassist=2\n[tilt]\nenabled=false\n" if "settings" in file else "[expedition]\nbest_seconds=321.5\n")
        words[file] = bytes(file)
    Settings.new(TEST_FILE).save_choice(&"ultra")
    var saved := bytes(TEST_FILE)
    game = load("res://lab.tscn").instantiate()
    focus_lost_before_the_start()
    root.add_child(game)
    current_scene = game
    await ticks(40)
    car = game.car
    var first := Switch.first_choice(OS.get_cmdline_user_args(),&"ultra")
    check(game.graphics.choice==first and wears(GraphicsProfile.resolve(first,phone,false)).is_empty(),"order: the game starts with %s %s" % [first,wears(GraphicsProfile.resolve(first,phone,false))])
    check(bytes(TEST_FILE)==saved,"order: and the start writes nothing")
    if not phone:
        await restore_original_ranges()
    await switch_twenty_times()
    await quick_requests_last_wins()
    await the_answer_comes_later()
    await wrong_names_do_nothing()
    await a_request_that_is_not_kept()
    await the_page_knows_the_next_start()
    await the_players_request_is_kept()
    await error_gives_back()
    await menu()
    await guard_steps_down()
    if not phone:
        await guard_looks_again()
        await guard_is_wired()
        await guard_and_the_player()
    await labels_fit()
    await failed_save()
    if phone:
        await a_phone_loads_nothing_of_a_pc()
        await a_phone_needs_no_new_shader()
    for file: String in OTHERS:
        check(bytes(file)==words[file],"other_files_untouched: %s is the same byte for byte" % file)
    DirAccess.remove_absolute(TEST_FILE)
    game.queue_free()
    for i in 3: # the audio thread lets go of a freed sound in real time
        OS.delay_msec(100)
        await process_frame

func _run() -> void:
    if not phone:
        resolve_matrix()
        order_of_the_decision()
        roundtrip_settings()
        package_has_the_files()
        menu_words_fit()
        guard_decides()
        guard_and_slow_screens()
        guard_has_its_place()
    await in_the_game()
    print("GFX_PROFILES failures=",failures)
    quit(1 if failures else 0)
