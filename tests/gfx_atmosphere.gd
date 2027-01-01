extends SceneTree
## The low haze (atmosphere_fx.gd): where and when it lies, what it writes, that it goes indoors, and that the
## ground stays to be seen from the roads.
## Headless draws nothing, so the Environment is read. Run plain, with -- --mobile-quality, with
## -- --gfx-profile=ultra and with -- --gfx-disable=haze. Run with --fixed-fps 120.
const GraphicsProfile = preload("res://graphics_profile.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const TempleLayout = preload("res://lost_temple_layout.gd")
const Terrain = preload("res://expedition_terrain.gd")
const FX := "res://atmosphere_fx.gd" # loaded, so that the test still runs where there is none
const TICK := 1.0/120.0
const FAR_OFF := {"the start":Vector2(8,-5),"view F":Vector2(245,600),"the town":Vector2(-375,-91),"the hangar":Vector2(466,341),"the temple":Vector2(95,-380)}
const CELL := 5.0       # metres between the points of the ground that seen_ground_stays_clear asks for
const SIGHT := 140.0    # metres, `far` of the camera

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
        fog_at_the_mill_only()
        no_fog_in_flight()
        no_jump_on_the_way()
        two_fields_only()
        await ticks(1)
        indoor_fade()
        layers_of_a_pc()
        far_origin_visible()
        sheets_over_the_ground()
        seen_ground_stays_clear()
        parted_by_a_van_on_the_ground()
        profile_switch()
        grows_by_rows()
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

## The haze at a place at the given hour, when everything has come to rest and the patch there is made.
func settled(night: float,snow: float,at: Vector3,indoors := false) -> float:
    for i in 120*90:
        var before := [fx.level,fx.outdoors,fx.grounded]
        fx.update_weather(night,snow,at,indoors)
        if i>40 and before==[fx.level,fx.outdoors,fx.grounded]:
            break
    return env.fog_height_density

func above(id: StringName) -> Vector3:
    return fx.middle(id)+Vector3.UP*4.0

func haze_of_the_hour() -> void:
    var at := above(&"mill")
    var day := settled(0.0,0.0,at)
    var dusk := settled(0.5,0.0,at)
    var night := settled(1.0,0.0,at)
    check(dusk>night and night>0.2 and day==0.0,"haze_of_the_hour: day %.3f, passage %.3f, night %.3f" % [day,dusk,night])
    check(dusk>0.6 if detailed() else dusk<0.45,"haze_of_the_hour: less of it on a phone, whose water keeps its colour")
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
    check(later>peak*0.5,"haze_of_the_hour: and thins slowly in the morning, %.3f after 20 s" % later)
    for i in 120*41:
        fx.update_weather(0.0,0.0,at,false)
    check(env.fog_height_density==0.0,"haze_of_the_hour: after a minute the height fog is off for the whole day")

## Nothing limits the height fog with the depth, so it may lie only where no low ground is in sight.
func fog_at_the_mill_only() -> void:
    for id: StringName in fx.PLACES:
        var got := settled(0.5,0.0,above(id))
        check((got>0.0)==(id==&"mill"),"fog_at_the_mill_only: %s %.3f" % [id,got])
        for other: StringName in fx.PLACES:
            if other>id:
                check(fx.PLACES[id].at.distance_to(fx.PLACES[other].at)>fx.PLACES[id].reach+fx.PLACES[other].reach,"fog_at_the_mill_only: %s and %s do not meet" % [id,other])
    for spot: String in FAR_OFF:
        var at: Vector2 = FAR_OFF[spot]
        check(settled(0.5,0.0,Vector3(at.x,Terrain.sample(at.x,at.y)+4.0,at.y))==0.0 and shown().is_empty(),"fog_at_the_mill_only: none at "+spot)
    # The heights are those of the water that the wheels meet, and of the ground in the clay pit.
    for id: StringName in fx.PLACES:
        var at: Vector2 = fx.PLACES[id].at
        var water: float = game.course.water_y_at_contact(Vector3(at.x,-100.0,at.y))
        check(is_equal_approx(fx.middle(id).y,Terrain.sample(at.x,at.y) if id==&"clay" else water),"fog_at_the_mill_only: %s lies at %.3f m" % [id,fx.middle(id).y])
    check(is_equal_approx(env.fog_height,fx.middle(&"mill").y+fx.FOG_TOP),"fog_at_the_mill_only: the fog ends %.2f m over the water" % fx.FOG_TOP)

## From the air one sees far, and the land there lies low: the fog would hide the whole town in its valley.
func no_fog_in_flight() -> void:
    var at := above(&"mill")
    var open := settled(0.5,0.0,at)
    fx.flying = true
    fx.update_weather(0.5,0.0,at,false)
    var first := env.fog_height_density
    check(first>open*0.9 and settled(0.5,0.0,at)==0.0,"no_fog_in_flight: it goes softly, %.3f of %.3f after one tick, then none" % [first,open])
    check(shown()==([&"mill"] if detailed() else []),"no_fog_in_flight: the patches of a PC stay")
    fx.flying = false
    check(settled(0.5,0.0,at)==open,"no_fog_in_flight: back on the ground it is there again")

func no_jump_on_the_way() -> void:
    settled(0.5,0.0,Vector3(0,500,0))
    var most := 0.0
    var levels := {}
    var before := env.fog_height_density
    # Down the whole course and over the mill ford at 60 km/h.
    for i in 120*25:
        var z := 20.0+i*60.0/3.6*TICK
        fx.update_weather(0.5,0.0,Vector3(0.0,Terrain.sample(0.0,z)+3.7,z),false)
        most = maxf(most,absf(env.fog_height_density-before))
        before = env.fog_height_density
        levels[env.fog_height] = true
    check(most<0.006 and levels.size()==1,"no_jump_on_the_way: %.4f at most in one tick, %d levels" % [most,levels.size()])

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
    settled(0.5,0.0,above(&"mill"))
    var after := _stored()
    var moved := before.keys().filter(func(key: String) -> bool: return before[key]!=after[key])
    moved.sort()
    check(moved==["fog_height_density"],"two_fields_only: %s, the height once at the start" % [moved])
    # Nothing has changed, so nothing is written: strange values stay.
    var kept := [env.fog_height,env.fog_height_density]
    env.fog_height = 77.0
    env.fog_height_density = 0.5
    fx.update_weather(0.5,0.0,above(&"mill"),false)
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
        var middle: Vector3 = fx.middle(id)
        for way in 4:
            var at: Vector3 = middle+Vector3(0,4,0)+Vector3.FORWARD.rotated(Vector3.UP,way*PI/2.0)*place.reach*0.6
            settled(0.5,0.0,at)
            if shown()!=[id]:
                check(false,"far_origin_visible: %s from %s" % [id,at])
        var layer: MeshInstance3D = fx.layers[id]
        var box := layer.global_transform*layer.mesh.get_aabb()
        check(box.grow(0.01).encloses(AABB(middle+Vector3(-place.half.x,0.3,-place.half.y),Vector3(place.half.x*2.0,1.0,place.half.y*2.0))),
            "far_origin_visible: %s is drawn where it lies: %s" % [id,box])
        settled(0.5,0.0,middle+Vector3(0,4,place.reach+1.0))
        check(shown().is_empty(),"far_origin_visible: %s is hidden beyond its range" % id)

func sheets_over_the_ground() -> void:
    for ford: Array in [[&"mill","ShallowFord"],[&"stone","Destinations/StoneFord"]]:
        var water: AABB = game.course.get_node(ford[1]).get_aabb()
        var place: Dictionary = fx.PLACES[ford[0]]
        var beyond := maxf(water.position.x-(place.at.x-place.half.x),place.at.x+place.half.x-water.end.x)
        check(beyond<12.0,"sheets_over_the_ground: %s, the haze goes %.0f m beyond the ends of the water" % [ford[0],maxf(beyond,0.0)])
    for id: StringName in fx.layers:
        var layer: MeshInstance3D = fx.layers[id]
        var arrays := layer.mesh.surface_get_arrays(0)
        var wrong := 0
        var cut := 0
        var hanging := 0
        for i in arrays[Mesh.ARRAY_VERTEX].size():
            var p: Vector3 = layer.global_transform*arrays[Mesh.ARRAY_VERTEX][i]
            var uv: Vector2 = arrays[Mesh.ARRAY_TEX_UV][i]
            var ground := maxf(Terrain.sample(p.x,p.z),game.course.water_y_at_contact(Vector3(p.x,-100.0,p.z)))
            wrong += int(absf(p.y-ground-uv.y)>0.01)
            hanging += int(uv.x>0.0 and p.y-ground>4.01)
            var rim := maxf(absf(p.x-layer.position.x)/fx.PLACES[id].half.x,absf(p.z-layer.position.z)/fx.PLACES[id].half.y)
            cut += int(rim>0.999 and uv.x>0.0)
        check(wrong==0 and cut==0 and hanging==0,"sheets_over_the_ground: %s, %d points, %d triangles, %d at a wrong height, %d not faded at the rim, %d in the air over falling land" % [id,
            arrays[Mesh.ARRAY_VERTEX].size(),arrays[Mesh.ARRAY_INDEX].size()/3,wrong,cut,hanging])

## From every road in reach of a place, all round: how much of the ground in sight the haze hides. The height
## fog is counted as the engine counts it, the sheets as haze_layer.gdshader does, where the cloud is thickest.
func seen_ground_stays_clear() -> void:
    var sink := 0.0 # of the sheets; a phone has none
    var cap := 0.0
    if fx.mist!=null:
        sink = _number(fx.mist.shader.code,"SINK")
        cap = _number(fx.mist.shader.code,"MOST")
        check(sink>0.0 and cap>0.0,"seen_ground_stays_clear: the shader says SINK %.2f and MOST %.2f" % [sink,cap])
    for id: StringName in fx.PLACES:
        var middle: Vector3 = fx.middle(id)
        var reach: float = fx.PLACES[id].reach
        var eyes := _eyes_on_the_roads(middle,reach)
        var grid := _ground_round(middle,reach+SIGHT)
        for hour: Array in [["by day",0.0],["in the passage",0.5],["at night",1.0]]:
            var too_much := 0
            var worst := 0.0
            for eye in eyes:
                settled(hour[1],0.0,eye)
                var seen := 0
                var hidden := 0
                for ray in 16:
                    var way := Vector2.RIGHT.rotated(TAU*ray/16.0)
                    var skyline := -INF
                    for step in range(1,int(SIGHT/CELL)+1):
                        var far := step*CELL
                        var q: Vector2 = (Vector2(eye.x,eye.z)+way*far-grid.corner)/CELL
                        var y: float = grid.heights[int(q.y)*grid.side+int(q.x)]
                        if (y-eye.y)/far<skyline:
                            continue # behind a hill
                        skyline = (y-eye.y)/far
                        seen += 1
                        var air := exp(-lerpf(0.0040,0.0048,hour[1])*far)
                        var added := 1.0-minf(air,exp(minf(0.0,(y-env.fog_height)*env.fog_height_density)))/air
                        var p := Vector3(eye.x+way.x*far,y,eye.z+way.y*far)
                        hidden += int(1.0-(1.0-added)*(1.0-_sheets_between(id,middle,eye,p,sink,cap))>0.25)
                worst = maxf(worst,float(hidden)/seen)
                too_much += int(float(hidden)/seen>0.3)
            check(too_much==0,"seen_ground_stays_clear: %s %s, %d of %d eyes lose over 0.3 of the ground in sight, %.2f at worst" % [id,hour[0],too_much,eyes.size(),worst])

func _number(code: String,name: String) -> float:
    var at := code.find("const float "+name+" = ")
    return code.substr(at).get_slice("= ",1).to_float() if at>=0 else 0.0

func _eyes_on_the_roads(middle: Vector3,reach: float) -> PackedVector3Array:
    var eyes := PackedVector3Array()
    for path: PackedVector2Array in Terrain.map_paths():
        var left := 0.0
        for i in path.size()-1:
            var long := path[i].distance_to(path[i+1])
            while left<long:
                var p := path[i].move_toward(path[i+1],left)
                if p.distance_to(Vector2(middle.x,middle.z))<reach:
                    eyes.append(Vector3(p.x,Terrain.sample(p.x,p.y)+3.9,p.y))
                left += 12.0
            left -= long
    return eyes

func _ground_round(middle: Vector3,span: float) -> Dictionary:
    var side := int(span*2.0/CELL)+3
    var corner := Vector2(middle.x-span-CELL,middle.z-span-CELL)
    var heights := PackedFloat32Array()
    for j in side:
        for i in side:
            heights.append(Terrain.sample(corner.x+(i+0.5)*CELL,corner.y+(j+0.5)*CELL))
    return {"side":side,"corner":corner,"heights":heights}

func _sheets_between(id: StringName,middle: Vector3,eye: Vector3,p: Vector3,sink: float,cap: float) -> float:
    if not fx.layers.has(id) or not fx.layers[id].visible:
        return 0.0
    var thick: float = fx.mist.get_shader_parameter("thick")
    var half: Vector2 = fx.PLACES[id].half
    var clear := 1.0
    for sheet: Vector2 in fx.SHEETS:
        var height := middle.y+sheet.x
        if (p.y-height)*(eye.y-height)>=0.0:
            continue
        var q := eye.lerp(p,(eye.y-height)/(eye.y-p.y))
        var share: float = sheet.y*fx.layers[id].rim(Vector2(q.x-middle.x,q.z-middle.z)/half)
        var over: float = height-fx.floor_at(q.x,q.z)
        var above_it := absf(eye.y-height)
        var away := eye.distance_to(q)
        var lies := thick*share*(1.0-smoothstep(fx.LOW.x,fx.LOW.y,over))*smoothstep(0.0,sink,over)/(above_it/away+0.08)
        clear *= 1.0-minf((1.0-exp(-lies))*smoothstep(0.15,0.8,above_it)*smoothstep(5.0,16.0,away),cap)
    return 1.0-clear

func parted_by_a_van_on_the_ground() -> void:
    if not detailed():
        return
    settled(0.5,0.0,above(&"stone"))
    var was: Vector3 = game.car.global_position
    for case: Array in [["in the ford",0.3,1.0],["in flight over it",12.0,0.0]]:
        game.car.global_position = fx.middle(&"stone")+Vector3.UP*case[1]
        fx._process(0.0)
        check(is_equal_approx(fx.mist.get_shader_parameter("parted"),case[2]),"parted_by_a_van_on_the_ground: %s %.2f" % [case[0],fx.mist.get_shader_parameter("parted")])
    game.car.global_position = was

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
    # None at all: the fog of the former profile goes too, and nothing is written any more.
    settled(0.5,0.0,above(&"mill"))
    var none := own.duplicate()
    none.haze = GraphicsProfile.HAZE_NONE
    fx.apply_profile(none,game.car,game.trailer_rig)
    check(env.fog_height_density==0.0 and fx.get_child_count()==0,"profile_switch: without haze the height fog is off at once")
    check(settled(0.5,0.0,above(&"mill"))==0.0,"profile_switch: and stays off in the passage")
    fx.apply_profile(own,game.car,game.trailer_rig)
    check(settled(0.5,0.0,above(&"mill"))>0.0,"profile_switch: and is back with the own profile")
    settled(0.5,0.0,above(&"pond"))
    check(get_node_count()==nodes and fx.get_child_count()==children,"profile_switch: nothing is left behind")

## At 120 km/h towards a place whose patch is not made yet: no tick makes more than a row of it, and it is there
## before anything of it could be seen.
func grows_by_rows() -> void:
    if not detailed():
        return
    fx.apply_profile(game._graphics_profile(),game.car,game.trailer_rig)
    for id: StringName in fx.PLACES:
        var patch: MeshInstance3D = fx.layers[id]
        var away: float = fx.PLACES[id].reach+5.0
        var most := 0
        while patch.mesh==null and away>0.0:
            var row: int = patch.row
            fx.update_weather(0.5,0.0,fx.middle(id)+Vector3(away,4.0,0.0),false)
            most = maxi(most,patch.row-row)
            away -= 120.0/3.6*TICK
        var near: float = fx._nearness(id,fx.middle(id)+Vector3(away,4.0,0.0))
        check(patch.mesh!=null and most==1 and near<0.05,"grows_by_rows: %s is made in %d ticks, where %.3f of it shows" % [id,patch.row,near])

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
    # Neither the eye in the cabin nor the panel under it is in the fog, in the middle of the ford.
    game._teleport(Vector3(-4,1.5,239),0.0)
    game.camera_mode = game.DRIVER_MODE
    await ticks(240)
    check(game.chase.global_position.y>env.fog_height+0.4,"the eye in the cabin is %.2f m over the fog of the ford" % (game.chase.global_position.y-env.fog_height))
    game.flight.start()
    await ticks(150)
    check(game.flight.active and env.fog_height_density==0.0,"no_fog_in_flight: none after the van has taken off from the ford")
    check(absf(env.fog_density-0.0048)<1e-5,"the density of the fog stays with day_night.gd")
