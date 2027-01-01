extends SceneTree
## The low haze (atmosphere_fx.gd): where and when it lies, what it writes, and that it goes indoors.
## Headless draws nothing, so the Environment is read. Run plain, with -- --mobile-quality, with
## -- --gfx-profile=ultra and with -- --gfx-disable=haze. Run with --fixed-fps 120.
const GraphicsProfile = preload("res://graphics_profile.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const TempleLayout = preload("res://lost_temple_layout.gd")
const Terrain = preload("res://expedition_terrain.gd")
const FX := "res://atmosphere_fx.gd" # loaded, so that the test still runs where there is none
const TICK := 1.0/120.0
const FAR_OFF := {"the start":Vector3(8,3,-5),"view F":Vector3(245,6,600),"the town":Vector3(-375,-25,-91),"the hangar":Vector3(466,46,341),"the temple":Vector3(95,16,-380)}

var failures := 0
var game: Node3D
var env: Environment
var fx: Node3D # null with --gfx-disable=haze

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
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    await ticks(60)
    env = (game.find_children("*","WorldEnvironment",true,false)[0] as WorldEnvironment).environment
    fx = game.get("atmosphere")
    switches()
    if fx!=null:
        game.set_physics_process(false) # the test calls the haze itself
        haze_of_the_hour()
        haze_where_it_is_low()
        under_the_eye()
        no_jump_on_the_way()
        two_fields_only()
        await ticks(1)
        indoor_fade()
        layers_of_a_pc()
        far_origin_visible()
        sheets_over_the_ground()
        profile_switch()
        game.set_physics_process(true)
        await in_the_game()
    print("GFX_ATMOSPHERE failures=",failures)
    quit(1 if failures else 0)

func profiles() -> void:
    for asked: StringName in [&"mobile",&"balanced",&"ultra"]:
        for web: bool in [false,true]:
            var got: Variant = GraphicsProfile.resolve(asked,false,web).get("haze")
            var expected: int = 1 if web or asked==&"mobile" else 2
            check(got==expected,"profiles: %s%s asks for haze %s" % [asked," in a browser" if web else "",got])

func switches() -> void:
    var off := GraphicsProfile.disabled("haze")
    check((fx==null)==off,"switches: the haze is %s" % ("off" if off else "there"))
    if off:
        check(game.get_node_or_null("Atmosphere")==null and env.fog_height_density==0.0 and env.fog_height==0.0,
            "switches: without it the height fog is that of 0.44")

## The haze at a place at the given hour, when everything has come to rest.
func settled(night: float,snow: float,at: Vector3,indoors := false) -> float:
    for i in 120*90:
        var before := [fx.level,fx.outdoors]
        fx.update_weather(night,snow,at,indoors)
        if i>0 and before==[fx.level,fx.outdoors]:
            break
    return env.fog_height_density

func above(id: StringName) -> Vector3:
    return fx.PLACES[id].at+Vector3.UP*4.0

func haze_of_the_hour() -> void:
    var at := above(&"mill")
    var day := settled(0.0,0.0,at)
    var dusk := settled(0.5,0.0,at)
    var night := settled(1.0,0.0,at)
    check(dusk>night and night>day and day>0.0,"haze_of_the_hour: day %.3f, passage %.3f, night %.3f" % [day,dusk,night])
    var most := 0.0
    for i in 100:
        most = maxf(most,absf(fx.share_of((i+1)/100.0)-fx.share_of(i/100.0)))
    check(most<0.05,"haze_of_the_hour: no step in it, at most %.3f for a hundredth of the passage" % most)
    for dark in [0.0,0.5,1.0]:
        check(settled(dark,1.0,at)==0.0,"haze_of_the_hour: none in a blizzard, night %.1f" % dark)
    # The passage takes 0.74 s: the haze must be there in it, and stay for a while.
    settled(1.0,0.0,at)
    var blend := 1.0
    var peak := 0.0
    while blend>0.0:
        blend = move_toward(blend,0.0,TICK*1.35)
        fx.update_weather(blend,0.0,at,false)
        peak = maxf(peak,env.fog_height_density)
    check(peak>dusk*0.9,"haze_of_the_hour: it gathers within the passage, %.3f of %.3f" % [peak,dusk])
    for i in 120*20:
        fx.update_weather(0.0,0.0,at,false)
    var later := env.fog_height_density
    check(later<peak and later>day*1.5,"haze_of_the_hour: and thins slowly in the morning, %.3f after 20 s" % later)

func haze_where_it_is_low() -> void:
    for id: StringName in fx.PLACES:
        var place: Dictionary = fx.PLACES[id]
        var got := settled(0.5,0.0,above(id))
        var ground: float = Terrain.sample(place.at.x,place.at.z)
        var depth: float = env.fog_height-ground
        check(got>0.0 and depth>0.3 and depth<2.0 and ground>place.at.y-1.0 and ground<place.at.y+0.3,
            "haze_where_it_is_low: %s %.3f, %.2f m deep over the ground at %.2f" % [id,got,depth,ground])
        for other: StringName in fx.PLACES:
            if other>id:
                check(place.at.distance_to(fx.PLACES[other].at)>place.reach+fx.PLACES[other].reach,"haze_where_it_is_low: %s and %s do not meet" % [id,other])
    for spot: String in FAR_OFF:
        check(settled(0.5,0.0,FAR_OFF[spot])==0.0,"haze_where_it_is_low: none at "+spot)

func under_the_eye() -> void:
    for id: StringName in fx.PLACES:
        for lift: float in [1.6,0.9,-3.0]:
            var eye: Vector3 = fx.PLACES[id].at+Vector3.UP*lift
            settled(0.5,0.0,eye)
            check(env.fog_height<=eye.y-0.4,"under_the_eye: %s, the eye at %.1f m, the haze ends %.2f m under it" % [id,lift,eye.y-env.fog_height])

func no_jump_on_the_way() -> void:
    settled(0.5,0.0,Vector3(0,500,0))
    var most := 0.0
    var heights := 0
    var before := env.fog_height_density
    var height := env.fog_height
    # Down the whole course and over the mill ford at 60 km/h.
    for i in 120*25:
        var z := 20.0+i*60.0/3.6*TICK
        fx.update_weather(0.5,0.0,Vector3(0.0,Terrain.sample(0.0,z)+3.7,z),false)
        most = maxf(most,absf(env.fog_height_density-before))
        before = env.fog_height_density
        heights += int(absf(env.fog_height-height)>0.1 and i>0 and before>0.01)
        height = env.fog_height
    check(most<0.006 and heights==0,"no_jump_on_the_way: %.4f at most in one tick, %d jumps of the level" % [most,heights])

func _stored() -> Dictionary:
    var values := {}
    for property in env.get_property_list():
        if property.usage&PROPERTY_USAGE_STORAGE:
            values[property.name] = env.get(property.name)
    return values

func two_fields_only() -> void:
    settled(0.0,0.0,Vector3(0,500,0))
    game.day_night.painted_night = -1.0
    game.day_night.advance(0.0,0.0) # the day paints anew what is its own
    var before := _stored()
    settled(0.5,0.0,above(&"stone"))
    var after := _stored()
    var moved := before.keys().filter(func(key: String) -> bool: return before[key]!=after[key])
    moved.sort()
    check(moved==["fog_height","fog_height_density"],"two_fields_only: %s" % [moved])
    # Nothing has changed, so nothing is written: strange values stay.
    var kept := [env.fog_height,env.fog_height_density]
    env.fog_height = 77.0
    env.fog_height_density = 0.5
    fx.update_weather(0.5,0.0,above(&"stone"),false)
    check(env.fog_height==77.0 and env.fog_height_density==0.5,"two_fields_only: and only when a value has changed")
    env.fog_height = kept[0]
    env.fog_height_density = kept[1]

func indoor_fade() -> void:
    var at := above(&"mill")
    var open := settled(0.5,0.0,at)
    for inside: bool in [true,false]:
        var most := 0.0
        var before := env.fog_height_density
        var took := 0
        while took<360 and not is_equal_approx(env.fog_height_density,0.0 if inside else open):
            fx.update_weather(0.5,0.0,at,inside)
            most = maxf(most,absf(env.fog_height_density-before))
            before = env.fog_height_density
            took += 1
        check(is_equal_approx(env.fog_height_density,0.0 if inside else open) and took>60 and took<200 and most<open*0.05,
            "indoor_fade: on the way %s in %.2f s, %.4f of %.3f at most in one tick" % ["in" if inside else "out",took*TICK,most,open])

func detailed() -> bool:
    return game._graphics_profile().haze>=GraphicsProfile.HAZE_LAYERS

func shown() -> Array:
    return fx.layers.keys().filter(func(id: StringName) -> bool: return fx.layers[id].visible)

func layers_of_a_pc() -> void:
    if not detailed():
        check(fx.layers.is_empty() and fx.get_child_count()==0 and fx.mist==null,"layers_of_a_pc: a phone has no layer and no material")
        for id: StringName in fx.PLACES:
            settled(0.5,0.0,above(id))
        check(fx.get_child_count()==0 and not ResourceLoader.has_cached(fx.LAYER),"layers_of_a_pc: nor does one come later, its shader is not even loaded")
        return
    check(fx.layers.size()<=4 and fx.layers.size()==fx.PLACES.size(),"layers_of_a_pc: %d of them" % fx.layers.size())
    check(game.warmup.has(fx.mist),"layers_of_a_pc: their shader is registered in the warm-up")
    var code: String = fx.mist.shader.code
    check(not "SCREEN_TEXTURE" in code and not "screen_texture" in code and not "depth_texture" in code and not "blend_add" in code,
        "layers_of_a_pc: neither the screen nor its depth is read")
    for night: float in [0.0,0.5,1.0]:
        settled(night,0.0,above(&"pond"))
        check(shown()==[&"pond"],"layers_of_a_pc: at the pond, night %.1f, shown: %s, thick %.3f" % [night,shown(),fx.mist.get_shader_parameter("thick")])
    settled(0.5,1.0,above(&"pond"))
    check(shown().is_empty() and not fx.is_processing(),"layers_of_a_pc: none in a blizzard, and no work for one")
    settled(0.5,0.0,above(&"pond"),true)
    check(shown().is_empty(),"layers_of_a_pc: none seen from under a roof")
    settled(0.5,0.0,above(&"pond"))
    fx._process(0.0)
    check(fx.mist.get_shader_parameter("van").is_equal_approx(game.car.global_position)
        and fx.mist.get_shader_parameter("tow").is_equal_approx(game.car.global_position),"layers_of_a_pc: they part round the van")

## A layer shows at a place far from the middle of the map, all round it, and nowhere else.
func far_origin_visible() -> void:
    for id: StringName in fx.layers:
        var place: Dictionary = fx.PLACES[id]
        for way in 4:
            var at: Vector3 = place.at+Vector3(0,4,0)+Vector3.FORWARD.rotated(Vector3.UP,way*PI/2.0)*place.reach*0.6
            settled(0.5,0.0,at)
            if shown()!=[id]:
                check(false,"far_origin_visible: %s from %s" % [id,at])
        var layer: MeshInstance3D = fx.layers[id]
        var box := layer.global_transform*layer.mesh.get_aabb()
        check(box.grow(0.01).encloses(AABB(place.at+Vector3(-place.half.x,0.3,-place.half.y),Vector3(place.half.x*2.0,1.0,place.half.y*2.0))),
            "far_origin_visible: %s is drawn where it lies: %s" % [id,box])
        settled(0.5,0.0,place.at+Vector3(0,4,place.reach+1.0))
        check(shown().is_empty(),"far_origin_visible: %s is hidden beyond its range" % id)

func sheets_over_the_ground() -> void:
    for id: StringName in fx.layers:
        var layer: MeshInstance3D = fx.layers[id]
        var arrays := layer.mesh.surface_get_arrays(0)
        var wrong := 0
        var cut := 0
        for i in arrays[Mesh.ARRAY_VERTEX].size():
            var p: Vector3 = layer.global_transform*arrays[Mesh.ARRAY_VERTEX][i]
            var uv: Vector2 = arrays[Mesh.ARRAY_TEX_UV][i]
            var ground := maxf(Terrain.sample(p.x,p.z),fx.PLACES[id].at.y)
            wrong += int(absf(p.y-ground-uv.y)>0.01)
            var rim := maxf(absf(p.x-layer.position.x)/fx.PLACES[id].half.x,absf(p.z-layer.position.z)/fx.PLACES[id].half.y)
            cut += int(rim>0.999 and uv.x>0.0)
        check(wrong==0 and cut==0,"sheets_over_the_ground: %s, %d points, %d triangles, %d at a wrong height, %d not faded at the rim" % [id,
            arrays[Mesh.ARRAY_VERTEX].size(),arrays[Mesh.ARRAY_INDEX].size()/3,wrong,cut])

## Another profile in the running game, and back.
func profile_switch() -> void:
    settled(0.5,0.0,above(&"pond"))
    var nodes := get_node_count()
    var children: int = fx.get_child_count()
    var own: Dictionary = game._graphics_profile()
    for asked: StringName in [&"mobile",&"ultra",&"balanced",&"mobile"]:
        var profile := GraphicsProfile.resolve(asked,false,false)
        fx.apply_profile(profile,game.car,game.trailer_rig)
        settled(0.5,0.0,above(&"pond"))
        check((fx.get_child_count()>0)==(profile.haze>=GraphicsProfile.HAZE_LAYERS) and (shown()==[&"pond"])==(profile.haze>=GraphicsProfile.HAZE_LAYERS),
            "profile_switch: %s has %d layers" % [asked,fx.layers.size()])
    fx.apply_profile(own,game.car,game.trailer_rig)
    settled(0.5,0.0,above(&"pond"))
    check(get_node_count()==nodes and fx.get_child_count()==children,"profile_switch: nothing is left behind")

## Through lab.gd, with the real camera: into the temple, on its roof and out on the far side; then to the ford.
func in_the_game() -> void:
    for stop: Array in [["before the temple",Vector3(95,13.2,-375),PI,1.0],["in the tomb",Vector3(95,13.2,-412),PI,0.0],
            ["on the far side",Vector3(95,13.2,-452),PI,1.0],["on the roof",Vector3(95,29.5,-415),PI,1.0]]:
        game._teleport(stop[1],stop[2])
        await ticks(300)
        var eye: Vector3 = game.chase.global_position
        check(fx.outdoors==stop[3],"indoor_fade: %s, the eye at %.1f %.1f %.1f" % [stop[0],eye.x,eye.y,eye.z])
    game.day_night.toggle()
    game._teleport(Vector3(-4,1.5,226),0.0)
    await ticks(300)
    check(env.fog_height_density>0.1,"at the mill at night the haze is %.3f up to %.2f m" % [env.fog_height_density,env.fog_height])
    check(absf(env.fog_density-0.0048)<1e-5,"the density of the fog stays with day_night.gd")
