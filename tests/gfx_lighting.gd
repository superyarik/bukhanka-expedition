extends SceneTree
## Graphics profiles and the one owner of SSAO, glow, the colour adjustments and the sun shadow's reach.
## Headless draws none of them, so the Environment and the sun are read. Run plain, with
## -- --mobile-quality and with -- --gfx-disable=ao,glow. Run with --fixed-fps 120.
const GraphicsProfile = preload("res://graphics_profile.gd")
const GraphicsLighting = preload("res://graphics_lighting.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const OWNED := ["ssao_enabled","ssao_radius","ssao_intensity","glow_enabled",
    "adjustment_enabled","adjustment_brightness","adjustment_contrast","adjustment_saturation"]
const PAINTED := ["fog_density","fog_light_color","ambient_light_color","ambient_light_energy"]
const SKY := ["sky_top_color","sky_horizon_color","ground_horizon_color","ground_bottom_color"]
var game: Node3D
var env: Environment
var sun: DirectionalLight3D
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func _run() -> void:
    _profile_defaults()
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    for i in 120:
        await physics_frame
    env = (game.find_children("*","WorldEnvironment",true,false)[0] as WorldEnvironment).environment
    sun = game.find_children("*","DirectionalLight3D",true,false)[0]
    _game_lighting()
    _repeat_apply()
    _day_night_snow_roundtrip()
    _lamp_halos()
    print("GFX_LIGHTING failures=",failures)
    quit(1 if failures else 0)

func _profile_defaults() -> void:
    var phone := GraphicsProfile.resolve(&"auto",true,false)
    check(phone.id==&"mobile" and not phone.ssao and not phone.glow and is_equal_approx(phone.scale_3d,0.7)
        and is_equal_approx(phone.shadow_m,MobileQuality.SUN_SHADOW_DISTANCE),"a phone gets the mobile profile: %s" % phone)
    check(not phone.van_shade,"no baked van shade on a phone")
    var pc := GraphicsProfile.resolve(&"auto",false,false)
    check(pc.id==&"balanced" and not pc.ssao and pc.glow and is_equal_approx(pc.shadow_m,55.0) and is_equal_approx(pc.scale_3d,1.0),
        "a PC gets the balanced profile: %s" % pc)
    var ultra := GraphicsProfile.resolve(&"ultra",false,false)
    check(ultra.id==&"ultra" and not ultra.ssao and ultra.glow and is_equal_approx(ultra.shadow_m,90.0) and is_equal_approx(ultra.scale_3d,1.0),
        "a named profile is taken as asked: %s" % ultra)
    check(pc.van_shade and ultra.van_shade,"a PC keeps the van shade")
    check(GraphicsProfile.resolve(&"mobile",false,false)==phone,"mobile can be asked for on a PC")
    var asked_for := GraphicsProfile.resolve(&"balanced",true,false)
    check(asked_for.id==&"balanced" and not asked_for.glow and not asked_for.van_shade and is_equal_approx(asked_for.shadow_m,55.0),"balanced can be asked for on a phone, without the halos and the van shade: %s" % asked_for)
    check(GraphicsProfile.resolve(&"best",true,false)==phone and GraphicsProfile.resolve(&"",false,false)==pc,"an unknown name is auto")
    for asked: StringName in [&"auto",&"balanced",&"ultra"]:
        var web := GraphicsProfile.resolve(asked,false,true)
        check(web.id!=&"mobile" and not web.ssao and not web.glow and web.van_shade,"desktop browser, %s: no SSAO, no glow, the van shade" % asked)

## What the command line asks for, read here again so that the game's reading is checked against it.
func _asked() -> Dictionary:
    var named := &"auto"
    var off := PackedStringArray()
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--gfx-profile="):
            named = StringName(arg.trim_prefix("--gfx-profile="))
        if arg.begins_with("--gfx-disable="):
            off = arg.trim_prefix("--gfx-disable=").split(",")
    if "--mobile-quality" in OS.get_cmdline_user_args():
        named = &"mobile" # stronger than --gfx-profile
    return {"profile":GraphicsProfile.resolve(named,false,false),"off":off}

func _game_lighting() -> void:
    var asked := _asked()
    var profile: Dictionary = asked.profile
    var off: PackedStringArray = asked.off
    check(GraphicsProfile.disabled("ao")==("ao" in off) and GraphicsProfile.disabled("glow")==("glow" in off)
        and not GraphicsProfile.disabled("trees"),"--gfx-disable is read as a list: %s" % off)
    check(env.ssao_enabled==(profile.ssao and not "ao" in off),"%s: SSAO %s" % [profile.id,env.ssao_enabled])
    # Switching the engine's glow on alone moves half the pixels of a night frame, so no profile does.
    check(not env.glow_enabled,"%s: the engine's glow stays off" % profile.id)
    check(not env.adjustment_enabled and is_equal_approx(env.adjustment_brightness,1.0)
        and is_equal_approx(env.adjustment_contrast,1.0) and is_equal_approx(env.adjustment_saturation,1.0),
        "colour adjustments are neutral and off")
    check(is_equal_approx(sun.directional_shadow_max_distance,profile.shadow_m),
        "sun shadow reaches %.0f m" % sun.directional_shadow_max_distance)

func _snapshot() -> Dictionary:
    # Looked up again each time: a node made anew would not be the one the test holds.
    var world: WorldEnvironment = game.find_children("*","WorldEnvironment",true,false)[0]
    var values := {"nodes":get_node_count(),"env":world.environment.get_instance_id(),
        "sun":game.find_children("*","DirectionalLight3D",true,false)[0].get_instance_id(),
        "sun_shadow":sun.directional_shadow_max_distance,"sun_energy":sun.light_energy,"sun_color":sun.light_color}
    for field: String in OWNED+PAINTED:
        values[field] = env.get(field)
    var sky := env.sky.sky_material as ProceduralSkyMaterial
    for field: String in SKY:
        values[field] = sky.get(field)
    return values

## Which values of two snapshots differ by more than 0.001.
func _moved(from: Dictionary, to: Dictionary) -> Array:
    return from.keys().filter(func(key: String) -> bool:
        if from[key] is Color:
            var a: Color = from[key]
            var b: Color = to[key]
            return maxf(maxf(absf(a.r-b.r),absf(a.g-b.g)),maxf(absf(a.b-b.b),absf(a.a-b.a)))>0.001
        return absf(float(from[key])-float(to[key]))>0.001)

func _repeat_apply() -> void:
    var lighting := GraphicsLighting.new()
    var profile: Dictionary = _asked().profile
    var before := _snapshot()
    lighting.apply(env,sun,profile)
    var once := _snapshot()
    lighting.apply(env,sun,profile)
    var moved := _moved(before,once)+_moved(once,_snapshot())
    check(moved.is_empty(),"applying again keeps the nodes and values: %s" % [moved])
    # Another profile and back: nothing of the first one stays behind.
    lighting.apply(env,sun,GraphicsProfile.resolve(&"ultra",false,false))
    # A phone that has started with «Экономный» has one map, which is fine enough for 35 m only.
    var reach := 35.0 if "--mobile-quality" in OS.get_cmdline_user_args() else 90.0
    check(is_equal_approx(sun.directional_shadow_max_distance,reach),"the owner moves the sun shadow to another profile: %.0f m" % reach)
    lighting.apply(env,sun,profile)
    # No profile asks for SSAO today, but the owner must still switch it on for one that does, and off again.
    var asking := GraphicsProfile.resolve(&"ultra",false,false)
    asking.ssao = true
    lighting.apply(env,sun,asking)
    check(env.ssao_enabled==(not "ao" in _asked().off) and is_equal_approx(env.ssao_radius,0.8)
        and is_equal_approx(env.ssao_intensity,1.0),"a profile that asks gets SSAO, radius 0.8, intensity 1.0")
    lighting.apply(env,sun,GraphicsProfile.resolve(&"mobile",false,false))
    check(not env.ssao_enabled,"the phone profile takes SSAO away")
    lighting.apply(env,sun,profile)
    moved = _moved(before,_snapshot())
    check(moved.is_empty(),"back to the first profile: %s" % [moved])

func _day_night_snow_roundtrip() -> void:
    var lighting := GraphicsLighting.new()
    var profile: Dictionary = _asked().profile
    var atmosphere: Node = game.day_night
    var before := _snapshot()
    var darkest := 1.0
    for cycle in 20:
        atmosphere.toggle()
        atmosphere.advance(1.0,1.0) # a second is enough for the whole way into the night
        lighting.apply(env,sun,profile)
        darkest = minf(darkest,env.ambient_light_energy)
        atmosphere.toggle()
        atmosphere.advance(1.0,0.0)
        lighting.apply(env,sun,profile)
    check(darkest<0.2,"the cycles go through a snowy night: ambient %.3f" % darkest)
    var moved := _moved(before,_snapshot())
    check(moved.is_empty(),"20 day, night and snow cycles return the picture: %s" % [moved])

## The halo of every lit lamp stands where the lamp is and is as strong as the lamp.
func _lamp_halos() -> void:
    var asked := _asked()
    var wanted: bool = asked.profile.glow and not "glow" in asked.off
    var halos: Node = game.get("halos")
    check((halos!=null)==wanted,"%s: lamp halos %s" % [asked.profile.id,"there" if halos!=null else "not there"])
    if halos==null:
        return
    var lamps: Node3D = game.lamps
    var skin: Node3D = game.body_art
    var drive := func(brake: bool, back: bool, night: float) -> Dictionary:
        lamps.advance(0.0,night,brake,back,0.0)
        halos.update(night)
        var seen := {}
        for id: String in ["head","tail","stop","reverse"]:
            seen[id] = halos.strength(skin,id)
        return seen
    var idle: Dictionary = drive.call(false,false,1.0)
    check(idle.head>0.0 and idle.tail>0.0 and idle.stop==0.0 and idle.reverse==0.0,"running lamps at night: %s" % idle)
    var braking: Dictionary = drive.call(true,false,1.0)
    check(braking.stop>2.0*braking.tail and is_equal_approx(braking.tail,idle.tail),"stop lamps stand out from tail lamps: %s" % braking)
    var backing: Dictionary = drive.call(false,true,1.0)
    check(backing.reverse>0.0 and backing.stop==0.0,"reversing lamp: %s" % backing)
    var day: Dictionary = drive.call(true,true,0.0)
    check(day.values().max()==0.0,"no halo in daylight: %s" % day)
    lamps.set_headlights(false)
    var dark: Dictionary = drive.call(false,false,1.0)
    check(dark.head==0.0 and dark.tail==0.0,"lamps switched off, halos gone: %s" % dark)
    lamps.set_headlights(true)
    var at: Array = halos.places(skin,"reverse")
    check(at.size()==1 and at[0].distance_to(Vector3(-0.43,0.70,2.176))<0.02,"one halo on the reversing lamp: %s" % [at])
    at = halos.places(skin,"stop")
    check(at.size()==3 and at[0].x*at[1].x<0.0 and at[2].y>1.4 and at.all(func(p: Vector3) -> bool: return p.z>1.9),"a halo on each stop lamp, the third over the rear doors: %s" % [at])
    at = halos.places(skin,"head")
    check(at.size()==2 and at[0].z<-1.9 and at[1].z<-1.9,"a halo on each headlamp: %s" % [at])
    # A trailer copies the van's lamps.
    var trailer: RigidBody3D = game.trailer_rig.trailers[0]
    var set_of_lamps: Node3D = game.trailer_rig.trailer_lamps[trailer]
    lamps.advance(0.0,1.0,true,true,0.0)
    set_of_lamps.mirror(lamps)
    halos.update(1.0)
    check(halos.places(trailer,"tail_l").size()==1 and halos.strength(trailer,"tail_l")>0.5 and halos.strength(trailer,"tail_r")>0.5
        and halos.strength(trailer,"reverse")>0.0,"the trailer's lamps have halos")
    set_of_lamps.darken()
    halos.update(1.0)
    check(halos.strength(trailer,"tail_l")==0.0 and halos.strength(trailer,"reverse")==0.0,"an unhitched trailer has none")
    for variant in 2:
        game._set_eight_variant(variant)
        lamps.advance(0.0,1.0,true,true,0.0)
        halos.update(1.0)
        var big: Node3D = game.big_body_art[variant]
        var red := "rear" if variant==1 else "stop"
        check(halos.strength(big,"head")>0.0 and halos.strength(big,red)>0.0 and halos.places(big,red).size()==(2 if variant==1 else 3)
            and halos.strength(big,"reverse")>0.0,"8x8 %d has its halos" % variant)
        check(halos.strength(skin,"head")==0.0,"the hidden van shows none")
    game._set_eight_variant(-1)
