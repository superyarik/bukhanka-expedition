extends SceneTree
## Dust behind the wheels and the exhaust (vehicle_fx.gd): one effect for one contact, pools that last, nothing
## drawn when nothing lives. Run plain, with -- --mobile-quality, --gfx-profile=ultra, --gfx-disable=dust,
## --gfx-disable=exhaust and --gfx-disable=dust,exhaust.
const Fx = preload("res://vehicle_fx.gd")
const Terrain = preload("res://expedition_terrain.gd")
const EightArt = preload("res://eight_by_eight_art.gd")
const GraphicsProfile = preload("res://graphics_profile.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const FRAME := 1.0/60.0
const MAP := [Vector3(-470,8,490),Vector3(520,3,65),Vector3(95,13,-431),Vector3(245,4,627),Vector3(-430,-28,-125)]
var failures := 0
var game: Node3D
var car: Vehicle
var fx: Watched
var dusty := not GraphicsProfile.disabled("dust")
var fuming := not GraphicsProfile.disabled("exhaust")

## The effects of the game, but every puff is written down.
class Watched extends Fx:
    var left: Array[Dictionary] = []
    var resets := 0
    func reset_emitters() -> void:
        resets += 1
        super()
    var cut := 0.0 # seconds of life that a puff has lost to a new one
    func _leave_puff(pool: Pool,place: Vector3,velocity: Vector3,radius: float,lift: float,slope: Vector2,tint: Color) -> void:
        if pool.next<pool.node.multimesh.visible_instance_count: cut = maxf(cut,pool.births[pool.next]+pool.life-pool.clock)
        left.append({"dust":pool==dust,"place":place,"velocity":velocity,"radius":radius,"lift":lift,"slope":slope,"tint":tint,"at":_time})
        super(pool,place,velocity,radius,lift,slope,tint)
    func of(kind: bool) -> Array[Dictionary]:
        return left.filter(func(puff: Dictionary) -> bool: return puff.dust==kind)

## The ground of the game, but every look at it is counted.
class Counted extends Node3D:
    var looks := 0
    func dust_ground(x: float,z: float) -> Color:
        looks += 1
        return Terrain.dust_ground(x,z)

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n: await physics_frame

func _run() -> void:
    profiles()
    shader_is_cheap()
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    await ticks(20)
    car = game.car
    switches()
    watch()
    await one_effect_per_contact()
    if not dusty and not fuming:
        finish()
        return
    if dusty:
        await the_ground_is_asked_little()
        await the_border_does_not_flicker()
        await clods_as_before()
        await dust_from_eight()
        await trail_hangs_behind()
        await pool_lasts()
        await real_drives()
    if fuming:
        await pipes()
        await exhaust_follows_the_motor()
        await exhaust_survives_mute()
    await pool_reset()
    the_light_of_the_day()
    far_origin_visible()
    await twenty_rounds()
    finish()

func finish() -> void:
    print("FAILURES ",failures)
    quit(mini(failures,1))

## Puts the noting effects in the place of the game's own.
func watch() -> void:
    fx = Watched.new()
    fx._rng.seed = 1
    fx.course = game.course
    fx.set_profile(game._graphics_profile())
    root.add_child(fx)
    fx.bind_vehicle(game.body_art,EightArt.exhaust_mount(-1))
    game.vehicle_fx = fx

func profiles() -> void:
    for row: Array in [[&"mobile",true,false,24,12],[&"balanced",false,false,96,24],[&"ultra",false,false,96,24],[&"ultra",false,true,24,12],[&"",true,true,24,12]]:
        var profile := GraphicsProfile.resolve(row[0],row[1],row[2])
        check(profile.get("dust_cap")==row[3] and profile.get("exhaust_cap")==row[4],"profiles: %s%s: %s puffs of dust, %s of exhaust" % [profile.id," in a browser" if row[2] else "",profile.get("dust_cap"),profile.get("exhaust_cap")])
    # Another profile in the running game leaves nothing of the former one.
    var own := Fx.new()
    var made: Array[WeakRef] = []
    for id: StringName in [&"mobile",&"ultra",&"mobile"]:
        own.set_profile(GraphicsProfile.resolve(id,false,false))
        for pool: Fx.Pool in [own.dust,own.exhaust]:
            if pool!=null: made.append(weakref(pool.node))
    check(own.get_child_count()==int(dusty)+int(fuming) and made.filter(func(node: WeakRef) -> bool: return node.get_ref()!=null).size()==own.get_child_count(),"profiles: phone, PC, phone: %d pools, nothing else stays" % own.get_child_count())
    own.free()

func shader_is_cheap() -> void:
    var code: String = load(Fx.PUFF).code
    check("unshaded" in code and "depth_draw_never" in code,"the puffs take no lamps and write no depth")
    for costly: String in ["hint_screen_texture","hint_depth_texture","SCREEN_TEXTURE","DEPTH_TEXTURE"]:
        check(not costly in code,"the puffs do not read "+costly)
    var fragment := code.substr(code.find("void fragment"))
    check(fragment.count("texture(")<=1,"at most one look-up for a pixel")

func switches() -> void:
    var own: Node3D = game.vehicle_fx
    check((own.dust!=null)==dusty and (own.get_node_or_null("WheelDust")!=null)==dusty,"switches: %s dust" % ("there is" if dusty else "--gfx-disable=dust: no"))
    check((own.exhaust!=null)==fuming and (own.get_node_or_null("Exhaust")!=null)==fuming,"switches: %s exhaust" % ("there is" if fuming else "--gfx-disable=exhaust: no"))
    check(own.get_child_count()==int(dusty)+int(fuming),"one MultiMesh for each of them, no node for a puff")
    var shaders := {}
    for pool: Fx.Pool in [own.dust,own.exhaust]:
        if pool==null: continue
        shaders[pool.node.material_override.shader] = true
        check(game.warmup.has(pool.node.material_override),"the warm-up knows %s" % pool.node.name)
    check(shaders.size()==int(dusty or fuming),"one shader for both")

## Stands the van on a place of the map and lets it settle.
func stand(at: Vector2,yaw := PI,variant := -1) -> void:
    game._set_eight_variant(variant)
    game._teleport(Vector3(at.x,ground(at)+(0.64 if variant<0 else 0.9),at.y),yaw)
    await ticks(100)

func ground(at: Vector2) -> float:
    var query := PhysicsRayQueryParameters3D.create(Vector3(at.x,80,at.y),Vector3(at.x,-60,at.y))
    query.exclude = [car.get_rid()]
    var hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(query)
    return hit.position.y if hit else game.course.sample(at.x,at.y)

func road(z: float) -> Vector2:
    var p: Vector3 = game.course.point_at(z)
    return Vector2(p.x,p.z)

## The wheels as they are told: rolling with the van at `speed`, and at the rim faster by `over`.
func turn(speed: float,over: float,throttle: float,which := range(8)) -> void:
    car.linear_velocity = -car.global_basis.z*speed
    car.angular_velocity = Vector3.ZERO
    car.throttle_input = throttle
    car.current_gear = 1
    for i in car.wheel_array.size():
        var wheel: Wheel = car.wheel_array[i]
        wheel.local_velocity = Vector3(0,0,-speed)
        wheel.spin = (speed+(over if i in which else 0.0))/wheel.tire_radius

## What a second of this leaves, by the effect.
func effects(speed: float,over: float,throttle: float,seconds := 1.0) -> Dictionary:
    game.wet_fx.clear()
    game.mud_fx.clear()
    fx.left.clear()
    var before := [game.wet_fx.total_water,game.wet_fx.total_mud,game.mud_fx.total_spawned]
    for i in int(seconds*60.0):
        turn(speed,over,throttle)
        game._update_mud(FRAME)
        game.drift_smoke.sample(car,true)
        fx.advance(FRAME,car,0.0,true)
    var smokes: bool = game.drift_smoke.puffs.any(func(puff: CPUParticles3D) -> bool: return puff.emitting)
    game.drift_smoke.sample(car,false)
    return {"water":game.wet_fx.total_water-before[0],"clay":game.wet_fx.total_mud-before[1],"clods":game.mud_fx.total_spawned-before[2],"smoke":int(smokes),"dust":fx.of(true).size()}

func one_effect_per_contact() -> void:
    var dry := "dust" if dusty else "clods"
    # Place, name, speed, slip of the rim, throttle, what alone is to be seen ("": nothing).
    for row: Array in [
        [Vector2(-5,239),"no_dust_in_water: rolling through the mill ford",6.0,0.0,0.0,"water"],
        [Vector2(-5,239),"no_dust_in_water: spinning in the mill ford",0.0,8.0,1.0,"water"],
        [Vector2(468,65),"no_dust_in_water: rolling through the stone ford",6.0,0.0,0.0,"water"],
        [Vector2(228,-199),"one_effect_per_contact: wet clay",6.0,8.0,1.0,"clay"],
        [Vector2(290,181),"one_effect_per_contact: the drift pad",0.0,8.0,1.0,"smoke"],
        [road(100),"one_effect_per_contact: spinning in the wet ruts of the road",0.0,8.0,1.0,"clods"],
        [road(100),"one_effect_per_contact: rolling in the wet ruts of the road",8.0,0.0,0.0,""],
        [road(57)+Vector2(7,0),"one_effect_per_contact: spinning on grass",0.0,8.0,1.0,"clods"],
        [road(57)+Vector2(7,0),"one_effect_per_contact: rolling on grass",8.0,0.0,0.0,""],
        [Vector2(-150,120),"one_effect_per_contact: spinning on a meadow far from the road",0.0,8.0,1.0,"clods"],
        [Vector2(-150,120),"one_effect_per_contact: rolling on a meadow far from the road",8.0,0.0,0.0,""],
        [road(57),"one_effect_per_contact: spinning on the dry road",0.0,8.0,1.0,dry],
        [road(57),"one_effect_per_contact: rolling on the dry road",8.0,0.0,0.0,"dust" if dusty else ""],
        [Vector2(-418,430),"one_effect_per_contact: rolling in the quarry",8.0,0.0,0.0,"dust" if dusty else ""],
        [Vector2(-340,545),"one_effect_per_contact: the gravel beside the clay",8.0,0.0,0.0,"dust" if dusty else ""],
        [Vector2(-375,-91),"one_effect_per_contact: asphalt",8.0,8.0,1.0,""],
        [road(8),"one_effect_per_contact: the first metres of the road, hard for the wheels though brown",8.0,8.0,1.0,""],
        # Green ground where no plants may stand, so that grass_coverage is 0.
        [Vector2(-100,-360),"no_dust_on_green: rolling on the bank of the pond",8.0,0.0,0.0,""],
        [Vector2(-100,-360),"no_dust_on_green: spinning on the bank of the pond",0.0,8.0,1.0,"clods"],
        [Vector2(482,82),"no_dust_on_green: rolling beside the stone ford",8.0,0.0,0.0,""],
        [Vector2(482,82),"no_dust_on_green: spinning beside the stone ford",0.0,8.0,1.0,"clods"],
        [Vector2(482,310),"no_dust_on_green: rolling at the hangar",8.0,0.0,0.0,""],
        [Vector2(482,310),"no_dust_on_green: spinning at the hangar",0.0,8.0,1.0,"clods"],
    ]:
        await stand(row[0])
        var seen := effects(row[2],row[3],row[4])
        var shown := seen.keys().filter(func(kind: String) -> bool: return seen[kind]>0)
        check(shown==([] if row[5]=="" else [row[5]]),"%s: %s, %s" % [row[1],row[5] if row[5] else "nothing",seen])
    var green := 0
    var bare := 0
    for x in range(-520,560,6):
        for z in range(-500,720,6):
            var ground_here := Terrain.dust_ground(x,z)
            green += int(ground_here.a<1.0 and ground_here.g>ground_here.r)
            bare += int(ground_here.a<1.0)
    check(green==0 and bare>1000,"no_dust_on_green: of %d dry places of the map %d are green" % [bare,green])
    # In snow all is as it was: a spinning wheel throws its clods, and there is no dust.
    await stand(road(57))
    game.winter.cover = 1.0
    var spun := effects(0.0,8.0,1.0)
    var rolled := effects(8.0,0.0,0.0)
    game.winter.cover = 0.0
    check(spun.clods>0 and spun.dust==0 and rolled.values().max()==0,"one_effect_per_contact: in snow there is no dust, and the clods stay: %s, %s" % [spun,rolled])

## A look at the ground costs more than all the rest: only a wheel with dust to raise takes one, and once for a place.
func the_ground_is_asked_little() -> void:
    for variant: int in [-1,0]:
        await stand(road(57),PI,variant)
        var counted := Counted.new()
        fx.course = counted
        var looks := PackedInt32Array()
        for row: Array in [[0.0,0.0,0.3],[1.5,0.0,0.3],[8.0,0.0,0.3],[0.0,8.0,1.0]]: # stands, creeps, rolls, spins
            fx.reset_emitters()
            counted.looks = 0
            effects(row[0],row[1],row[2])
            looks.append(counted.looks)
        fx.course = game.course
        counted.free()
        check(looks==PackedInt32Array([0,0,2,car.drive_wheels.size()]),"the_ground_is_asked_little: %d wheels, a second of standing, creeping, rolling, spinning: %s looks" % [car.wheel_array.size(),looks])

## Where soaked and dry ground meet, a wheel that rocks there keeps to one of them: to and fro by half a metre it does
## not ask again, and where the ground changes slowly it does not change its mind even if it asks.
func the_border_does_not_flicker() -> void:
    await stand(road(57))
    var steep := PackedInt32Array()
    var slow := PackedInt32Array()
    for z in range(700,1400):
        var here := Terrain.dust_ground(road(z*0.1).x+0.45,z*0.1).a
        var there := Terrain.dust_ground(road(z*0.1+0.64).x+0.45,z*0.1+0.64).a
        if (here<1.0)==(there<1.0): continue
        steep.append(rock(z*0.1,0.48))
        if minf(here,there)>0.87 and maxf(here,there)<1.13: slow.append(rock(z*0.1,0.64))
    steep.sort()
    slow.sort()
    check(steep.size()>5 and steep[-1]==0,"the_border_does_not_flicker: %d borders, a wheel rocks by 0.48 m: %d changes at most" % [steep.size(),steep[-1]])
    check(slow.size()>1 and slow[-1]==0,"the_border_does_not_flicker: %d slow borders, a wheel rocks by 0.64 m: %d changes at most" % [slow.size(),slow[-1]])

## How often the wheel changes between dust and clods while it goes to and fro along the road from z, so many metres.
func rock(z: float,way: float) -> int:
    fx.reset_emitters()
    var wheel: Wheel = car.wheel_array[2]
    wheel.local_velocity = Vector3.ZERO
    wheel.spin = 8.0/wheel.tire_radius # only a wheel with dust to raise asks for the ground
    var turns := 0
    var was := -1
    for i in 120:
        var at := z+way*(0.5-0.5*cos(i*0.5))
        wheel.last_collision_point = Vector3(road(at).x+0.45,0,at)
        var dry := int(fx.push_contact(2,wheel,"Dirt",1.0,0.0))
        turns += int(was>=0 and dry!=was)
        was = dry
    return turns

## The clods have the same numbers as without the dust wherever they are left to them.
func clods_as_before() -> void:
    for place: Array in [[road(100),"the wet ruts"],[road(57)+Vector2(7,0),"grass"]]:
        await stand(place[0])
        var thrown: Array[String] = []
        var bare := Fx.new()
        for which: Fx in [bare,fx]:
            game.vehicle_fx = which
            game.mud_fx.clear()
            game.mud_fx.rng.seed = 7
            for i in 30:
                turn(0.0,8.0,1.0)
                game._update_mud(FRAME)
            thrown.append(str(game.mud_fx.pool.slice(0,game.mud_fx.active_count).map(func(clod: RefCounted) -> Array: return [clod.position,clod.velocity,clod.color])))
        bare.free()
        check(thrown[0]==thrown[1] and thrown[0].length()>200,"clods_as_before: %s: the same clods with and without the dust" % place[1])

func dust_from_eight() -> void:
    for variant: int in [-1,0]:
        await stand(road(57),PI,variant)
        var name := "%d wheels" % car.wheel_array.size()
        check(effects(7.0/3.6,0.0,0.3).dust==0,"dust_from_eight: %s, 7 km/h: none" % name)
        check(effects(9.0/3.6,0.0,0.3).dust>2,"dust_from_eight: %s, 9 km/h: %d puffs" % [name,fx.left.size()])
        var thin: float = fx.left.map(func(puff: Dictionary) -> float: return puff.tint.a).max()
        check(behind(1.0),"trail_hangs_behind: %s, forwards: from the last axle only" % name)
        effects(40.0/3.6,0.0,0.3)
        var thick: float = fx.left.map(func(puff: Dictionary) -> float: return puff.tint.a).max()
        check(thick>thin*1.5,"dust_from_eight: %s: %.2f at 9 km/h, %.2f at 40" % [name,thin,thick])
        effects(-5.0,0.0,0.3)
        check(not fx.left.is_empty() and behind(-1.0),"trail_hangs_behind: %s, backwards: from the front axle only" % name)
        fx.reset_emitters()
        effects(0.0,8.0,1.0,2.0*(car.wheel_array.size()+6)/fx.dust.rate) # one round of the wheels, the last axle has four turns more
        var from := {}
        for puff in fx.of(true): from[nearest(puff.place)] = true
        check(fx.of(true).slice(0,3).filter(func(puff: Dictionary) -> bool: return car.wheel_array[nearest(puff.place)].position.z>1.0).size()==2,"a start with spinning wheels: %s: the last axle does not wait for the others" % name)
        check(from.size()==car.drive_wheels.size(),"a start with spinning wheels: dust from %d of %d driven wheels" % [from.size(),car.drive_wheels.size()])

## Every puff comes from a wheel of the last axle: `way` 1 is forwards.
func behind(way: float) -> bool:
    return fx.of(true).all(func(puff: Dictionary) -> bool: return car.wheel_array[nearest(puff.place)].position.z*way>1.0)

func nearest(place: Vector3) -> int:
    var found := 0
    for i in car.wheel_array.size():
        if car.wheel_array[i].last_collision_point.distance_to(place)<car.wheel_array[found].last_collision_point.distance_to(place): found = i
    return found

func trail_hangs_behind() -> void:
    await stand(road(57))
    effects(12.0,0.0,0.6)
    var tint: Color = Terrain.dust_ground(car.wheel_array[2].last_collision_point.x,car.wheel_array[2].last_collision_point.z)
    var ok := true
    var near := 0.0
    var high := 0.0
    for puff in fx.of(true):
        near = maxf(near,car.wheel_array[nearest(puff.place)].last_collision_point.distance_to(puff.place))
        ok = ok and puff.velocity.dot(-car.global_basis.z)<6.0
        high = maxf(high,top_of(puff))
        ok = ok and absf(puff.tint.h-tint.h)<0.04
    check(ok and near<0.55,"trail_hangs_behind: puffs start at the contact (%.2f m), in the hue of the ground, and fall behind the van" % near)
    check(high>0.9 and high<1.9,"trail_hangs_behind: the dust stands higher than the bumper and below the roof: %.2f m" % high)
    # Pale in the sun, in the white quarry too: lighter than the ground looks there, and that is lighter than its own colour.
    for place: Vector2 in [road(57),Vector2(-418,430)]:
        await stand(place)
        effects(12.0,0.0,0.6)
        var puff: Dictionary = fx.of(true)[0]
        var below: float = Terrain.dust_ground(puff.place.x,puff.place.z).get_luminance()*Fx.SUNLIT
        var sun: Vector3 = fx.dust.node.material_override.get_shader_parameter("day")
        var pale: float = (puff.tint*Color(sun.x,sun.y,sun.z)).clamp().get_luminance()
        check(pale>below*1.15,"trail_hangs_behind: the dust is lighter than the ground in the sun: %.2f, the ground %.2f" % [pale,below])

## As high as a puff of dust ever gets over the ground.
func top_of(puff: Dictionary) -> float:
    var high := 0.0
    for i in 21:
        var now := shape(puff,i*0.05)
        if now.alpha>0.08: high = maxf(high,now.place.y-puff.place.y+puff.lift+now.size.y)
    return high

## What vehicle_puff.gdshader makes of a puff at a share of its life. The numbers come out of its own text and uniforms.
func shape(puff: Dictionary,age: float) -> Dictionary:
    var material: ShaderMaterial = (fx.dust if puff.dust else fx.exhaust).node.material_override
    var code: String = material.shader.code
    var t: float = age*material.get_shader_parameter("life")
    var drag: float = material.get_shader_parameter("drag")
    var radius: float = puff.radius*lerpf(1.0,number(code,"BORN"),exp(-t*float(material.get_shader_parameter("grow"))))
    return {"place":puff.place+puff.velocity*(1.0-exp(-drag*t))/drag+Vector3.UP*t*float(material.get_shader_parameter("rise")),
        "size":Vector2(radius,radius*number(code,"FLAT"))/cos(PI/8.0),"alpha":puff.tint.a*(1.0-age)*(1.0+age)*smoothstep(0.0,number(code,"FRESH"),t)}

func number(code: String,constant: String) -> float:
    var at := code.find("const float %s = " % constant)
    assert(at>=0)
    return code.substr(at+15+constant.length(),8).to_float()

## Eight wheels that spin at speed for ten seconds: no puff gives way while it lives, and every wheel has its share.
func pool_lasts() -> void:
    await stand(road(57),PI,0)
    for rate: float in [120.0,60.0,24.0,12.0]:
        fx.left.clear()
        fx.cut = 0.0
        var most := 0
        for i in int(10.0*rate):
            turn(12.0,8.0,1.0)
            for k in car.wheel_array.size(): fx.push_contact(k,car.wheel_array[k],"Dirt",1.0,0.0)
            fx.advance(1.0/rate,car,0.0,true)
            most = maxi(most,fx.dust.alive())
        var shares := PackedInt32Array()
        shares.resize(car.wheel_array.size())
        for puff in fx.of(true): shares[nearest(puff.place)] += 1
        var least := 1000
        for share in shares: least = mini(least,share)
        var last := {}
        var pause := 0.0
        for puff in fx.of(true):
            var wheel := nearest(puff.place)
            if last.has(wheel): pause = maxf(pause,puff.at-last[wheel])
            last[wheel] = puff.at
        var pace := minf(fx.dust.rate,rate) # one puff a frame is sure
        check(fx.cut<=0.0 and most<=fx.dust.births.size() and most>fx.dust.births.size()*0.6 and least>0.6*10.0*pace/8.0 and pause<2.0*8.0/pace,"pool_lasts: %d wheels at %d frames a second: at most %d of %d alive, none cut short (%.2f s), %d to a wheel at least, its longest pause %.2f s" % [shares.size(),rate,most,fx.dust.births.size(),fx.cut,least,pause])
    # Wheels that begin together, or one soon after the other, do not know of each other yet.
    fx.cut = 0.0
    for apart in 8:
        fx.reset_emitters()
        for i in int(fx.dust.life*2.0*120.0):
            turn(12.0,8.0,1.0)
            for k in car.wheel_array.size():
                if i>=k*apart: fx.push_contact(k,car.wheel_array[k],"Dirt",1.0,0.0)
            fx.advance(1.0/120.0,car,0.0,true)
        for i in int(fx.dust.life*60.0)+2: fx.advance(FRAME,car,0.0,true)
    check(fx.cut<=0.0,"pool_lasts: the first puffs of eight wheels are not cut short either (%.2f s)" % fx.cut)
    for k in car.wheel_array.size(): fx.push_contact(k,car.wheel_array[k],"Dirt",1.0,0.0)
    var node := fx.dust.node
    check(node.visible and fx.dust.alive()>0,"the dust is drawn while it lives")
    for i in int(fx.dust.life*60.0)+2: fx.advance(FRAME,car,0.0,true)
    check(not node.visible and node.multimesh.visible_instance_count==0 and fx.dust.alive()==0,"nothing lives, nothing is drawn")

## The real van on real ground: it bounces, and the trail must hold all the same.
func real_drives() -> void:
    var quarry := Vector2(-418,488)
    for row: Array in [[quarry,0.0,-1,10.0],[quarry,0.0,-1,25.0],[quarry,0.0,-1,30.0],[quarry,0.0,-1,35.0],[quarry,0.0,-1,40.0],[quarry,0.0,-1,60.0],
            [quarry,0.0,0,20.0],[quarry,0.0,0,30.0],[road(26),PI,-1,30.0],[road(2),PI,-1,60.0],[road(152),PI,-1,45.0]]:
        await stand(row[0],row[1],row[2])
        game.camera_mode = 0
        fx.left.clear()
        fx.cut = 0.0
        var speed: float = row[3]/3.6
        var worst := 0.0
        var flown := 0 # ticks of the longest time without contact
        var flying := [0,0]
        var bounces := 0
        var open := 0.0
        var last := {} # of every wheel: when its last puff came, on the clock of its time on dry ground
        var gap := 0.0
        var seen := 0
        var shares := [0,0]
        var lost := [0,0] # ticks without contact, or on the grass beside the road
        for i in int(minf(6.0,48.0/speed)*120.0):
            await physics_frame
            for puff in fx.left.slice(seen):
                if not puff.dust: continue
                var k := car.wheel_array.size()-1-nearest(puff.place)
                var at: float = puff.at-lost[k]/120.0
                if last.has(k): gap = maxf(gap,at-last[k])
                last[k] = at
                shares[k] += 1
            seen = fx.left.size()
            var ahead := -car.global_basis.z
            car.linear_velocity += ahead*clampf(speed-car.linear_velocity.dot(ahead),-0.5,0.5)
            # On the road it keeps to the middle of it, in the quarry it goes straight on.
            car.angular_velocity.y = clampf(wrapf(game.course.yaw_at(car.position.z)+clampf((Terrain.center_x(car.position.z)-car.position.x)*0.3,-0.4,0.4)-car.rotation.y,-PI,PI)*6.0,-1.0,1.0) if row[1]==PI else 0.0
            for k in 2:
                var wheel: Wheel = car.wheel_array[-1-k]
                var off := not wheel.is_colliding() or wheel.spring_force<=28.0
                bounces += int(off and flying[k]==0)
                flying[k] = flying[k]+1 if off else 0
                lost[k] += int(off or not fx._tracks[car.wheel_array.size()-1-k].dry)
                flown = maxi(flown,flying[k])
            if i%3==0: worst = maxf(worst,covered())
            if i>180 and i%30==0 and row[3]>=25.0 and row[0]==quarry: open = maxf(open,hole_in_trail(speed))
        var label := "%d wheels, %d km/h%s" % [car.wheel_array.size(),row[3]," on the washboard" if row[0].y>150.0 and row[1]==PI else " on the road" if row[1]==PI else ""]
        check(fx.of(true).size()>15 and fx.cut<=0.0 and shares.min()>7 and gap<3.0*2.0/fx.dust.rate+0.05,"real_drives: %s: %d puffs, longest gap %.2f s on dry ground, %d bounces, the longest %.2f s" % [label,fx.of(true).size(),gap,bounces,flown/120.0])
        if "washboard" in label: check(bounces>0,"real_drives: the washboard throws the rear wheels off the ground")
        if row[3]>=25.0 and row[0]==quarry: check(open<0.35,"the_trail_is_joined: %s: from the wheels to %.1f m behind them, %.2f m without dust at most" % [label,minf(8.0,speed*fx.dust.life*0.7),open])
        covers("real_drives: "+label,worst)
    # The pedal to the floor, with the camera as far as it is by itself and as near as it goes.
    for row: Array in [[-1,1.0],[0,1.0],[-1,0.58],[0,0.58]]:
        await stand(road(57),PI,row[0])
        game.zoom_factor = row[1]
        await ticks(150)
        fx.left.clear()
        var worst := 0.0
        Input.action_press("Throttle")
        for i in 360:
            await physics_frame
            if i%3==0: worst = maxf(worst,covered())
        Input.action_release("Throttle")
        covers("a start of %d wheels%s" % [car.wheel_array.size(),", the camera near" if row[1]<1.0 else ""],worst)
    game.zoom_factor = 1.0
    await ticks(150)
    # The worst that standing gives: all wheels spin and the motor is at its limit. When winter comes, the steam
    # is there after a second, and the snow (0.05 of its cover by then) ends the dust only after four.
    for row: Array in [[-1,0.0,0.0],[0,0.0,0.0],[-1,1.0,0.05],[0,1.0,0.05]]:
        await stand(road(57),PI,row[0])
        fx.left.clear()
        var worst := 0.0
        for i in 210:
            turn(0.0,8.0,1.0)
            car.motor_rpm = car.max_rpm
            car.throttle_amount = 1.0
            for k in car.wheel_array.size(): fx.push_contact(k,car.wheel_array[k],"Dirt",1.0,row[2])
            fx.advance(FRAME,car,row[1],false)
            if i%3==0: worst = maxf(worst,covered())
        covers("%d spinning wheels%s" % [car.wheel_array.size()," when winter comes" if row[1]>0.0 else ""],worst)
    game._set_eight_variant(-1)

## Metres of the way behind the rear wheels, up to 8 or as far as the dust lasts, over which no puff of some strength hangs.
func hole_in_trail(speed: float) -> float:
    var back := car.global_basis.z
    var from: Vector3 = car.wheel_array[-1].last_collision_point
    var reach := PackedVector2Array()
    for puff in fx.of(true):
        var age: float = (fx._time-puff.at)/fx.dust.life
        if age>=1.0: continue
        var now := shape(puff,age)
        # Half of a soft puff is strong enough to be seen.
        if now.alpha>0.15: reach.append(Vector2((now.place-from).dot(back),now.size.x*0.6))
    var longest := 0.0
    var open := 0.0
    for i in range(3,int(minf(8.0,speed*fx.dust.life*0.7)*10.0)):
        open = 0.0 if Array(reach).any(func(puff: Vector2) -> bool: return absf(puff.x-i*0.1)<puff.y) else open+0.1
        longest = maxf(longest,open)
    return longest

func covers(label: String,share: float) -> void:
    if MobileQuality.wanted(): check(share<=0.20 and share>0.005,"%s: the puffs cover at most %.3f of the picture of a phone" % [label,share])
    else: print("INFO covered: %s: %.3f" % [label,share])

## The share of the picture that the living puffs cover from the camera, each place counted as often as it is drawn.
func covered() -> float:
    var camera: Camera3D = game.chase
    var tall := tan(deg_to_rad(camera.fov)*0.5)
    var screen := PackedVector2Array([Vector2(-20.0/9.0,-1),Vector2(20.0/9.0,-1),Vector2(20.0/9.0,1),Vector2(-20.0/9.0,1)])
    var sum := 0.0
    for puff in fx.left:
        var age: float = (fx._time-puff.at)/(fx.dust if puff.dust else fx.exhaust).life
        if age>=1.0: continue
        var now := shape(puff,age)
        var at: Vector3 = camera.global_transform.affine_inverse()*now.place
        if -at.z<number(load(Fx.PUFF).code,"NEAR"): continue
        now.size *= minf(1.0,-at.z*float(fx.dust.node.material_override.get_shader_parameter("wide"))/(now.size.x*cos(PI/8.0)))
        var rim := PackedVector2Array()
        for i in 8: rim.append((Vector2(at.x,at.y)+Vector2.from_angle((i+0.5)*TAU/8.0)*now.size)/(-at.z*tall))
        for part in Geometry2D.intersect_polygons(rim,screen):
            var area := 0.0
            for i in part.size(): area += part[i].cross(part[(i+1)%part.size()])*0.5
            sum += absf(area)
    return sum/(4.0*20.0/9.0)

func pipes() -> void:
    # The van: the middle of the ring of vertices at the end of the pipe.
    var ring := Vector3.ZERO
    var count := 0
    for part: MeshInstance3D in game.body_art.find_children("*","MeshInstance3D",true,false):
        for i in part.mesh.get_surface_count() if part.mesh is ArrayMesh else 0:
            if part.mesh.surface_get_material(i).resource_name!="cabin": continue
            var seen := {}
            for p: Vector3 in part.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
                if p.x<-0.5 and p.x>-0.65 and p.y<0.06 and p.z>2.12 and p.z<2.16: seen[p.snappedf(0.001)] = true
            for p: Vector3 in seen: ring += p
            count += seen.size()
    var mouth := EightArt.exhaust_mount(-1)
    check(count>=5 and (ring/maxi(count,1)).distance_to(mouth.origin)<0.03 and mouth.basis.z.z>0.9,"pipes: the exhaust of the van leaves the end of its pipe, %.3f m from its middle" % (ring/maxi(count,1)).distance_to(mouth.origin))
    # The 8x8 have no pipe: under the left half of the rear bumper, between the rail of the frame and the tow hook.
    for variant in 2:
        var p := EightArt.exhaust_mount(variant).origin
        check(p.x<-0.155 and p.x>-0.48 and p.y<0.48 and p.y>0.05 and p.z>2.09 and p.z<2.30,"pipes: 8x8 %d: %s" % [variant,p])
    for variant: int in [0,1,-1]:
        await stand(road(57),PI,variant)
        fx.left.clear()
        car.motor_rpm = car.idle_rpm
        for i in 60: fx.advance(FRAME,car,0.0,false)
        var art: Node3D = game.body_art if variant<0 else game.big_body_art[variant]
        var out := art.global_transform*EightArt.exhaust_mount(variant).origin
        var puffs := fx.of(false)
        check(puffs.size()>2 and puffs.all(func(puff: Dictionary) -> bool: return puff.place.distance_to(out)<0.08 and puff.velocity.dot(art.global_basis.z)>0.0),"pipes: variant %d: %d puffs, all from there and backwards" % [variant,puffs.size()])

## Seconds of a motor in that state: the puffs it leaves.
func run_motor(rpm: float,pull: float,cold: float,flying := false,seconds := 2.0) -> Array[Dictionary]:
    fx.reset_emitters()
    car.linear_velocity = Vector3.ZERO
    for i in int(seconds*60.0):
        car.motor_rpm = rpm
        car.throttle_amount = pull
        if i==int(seconds*30.0): fx.left.clear()
        fx.advance(FRAME,car,cold,flying)
    return fx.of(false)

func mean(puffs: Array[Dictionary],of: Callable) -> float:
    var sum := 0.0
    for puff in puffs: sum += of.call(puff)
    return sum/maxi(puffs.size(),1)

func exhaust_follows_the_motor() -> void:
    await stand(road(57))
    var wide := func(puff: Dictionary) -> float: return puff.radius
    var thick := func(puff: Dictionary) -> float: return puff.tint.a
    var fast := func(puff: Dictionary) -> float: return puff.velocity.length()
    var light := func(puff: Dictionary) -> float: return puff.tint.v
    var idle := run_motor(car.idle_rpm,0.0,0.0)
    var full := run_motor(car.max_rpm*0.8,1.0,0.0)
    var winter := run_motor(car.idle_rpm,0.0,1.0)
    check(idle.size()>=4 and full.size()>idle.size() and mean(full,wide)>mean(idle,wide)*1.5 and mean(full,fast)>mean(idle,fast)*2.0 and mean(full,thick)>mean(idle,thick),"exhaust: thin at idle (%d puffs, %.2f m), longer under load (%d, %.2f m)" % [idle.size(),mean(idle,wide),full.size(),mean(full,wide)])
    check(mean(winter,thick)>mean(idle,thick)*1.4 and mean(winter,wide)>mean(idle,wide)*1.2 and mean(winter,light)>mean(idle,light),"exhaust: more steam in winter (%.2f, was %.2f)" % [mean(winter,thick),mean(idle,thick)])
    check(run_motor(0.0,0.0,0.0).is_empty(),"exhaust: none with the motor off")
    check(run_motor(car.idle_rpm,0.0,1.0,true).is_empty(),"exhaust: none in flight")
    fx.cut = 0.0
    run_motor(car.max_rpm,1.0,1.0,false,8.0)
    check(fx.cut<=0.0 and fx.exhaust.alive()<=fx.exhaust.births.size(),"exhaust: %d of %d puffs at full load, none cut short" % [fx.exhaust.alive(),fx.exhaust.births.size()])

## The sound key F is for the ears: the smoke does not change by one puff.
func exhaust_survives_mute() -> void:
    await stand(road(57))
    var counts := []
    for on: bool in [true,false]:
        game.audio_on = on
        fx.left.clear()
        fx.reset_emitters()
        for i in 90: await process_frame
        counts.append(fx.of(false).size())
    game.audio_on = true
    check(counts[0]>3 and absi(counts[0]-counts[1])<=1,"exhaust_survives_mute: %d puffs with the sound, %d without" % counts)

## A new place, another van, take-off and landing: nothing starts between the old place and the new one.
func pool_reset() -> void:
    for how: String in ["R","N","another van","back to the van"]:
        await stand(road(57))
        turn(8.0,0.0,0.3)
        for i in 30:
            turn(8.0,0.0,0.3)
            game._update_mud(FRAME)
            fx.advance(FRAME,car,0.0,false)
        fx.left.clear()
        fx.resets = 0
        var old := car.global_position
        match how:
            "R":
                game.last_safe = Vector3(road(20).x,ground(road(20))+0.64,20)
                game._recover()
            "N": game._open_world()
            "another van":
                game._set_eight_variant(0)
                game._teleport(Vector3(road(20).x,ground(road(20))+0.9,20),PI)
            "back to the van":
                game._set_eight_variant(0)
                game._set_eight_variant(-1)
                game._teleport(Vector3(road(20).x,ground(road(20))+0.64,20),PI)
        for i in 90: await physics_frame
        var stray := fx.left.filter(func(puff: Dictionary) -> bool: return puff.place.distance_to(car.global_position)>6.0).size()
        check(old.distance_to(car.global_position)>10.0 and stray==0 and fx.resets>0,"pool_reset: %s: the emitters begin anew, %d puffs, %d of them not at the van" % [how,fx.left.size(),stray])
    await stand(Vector2(8,-5))
    fx.resets = 0
    game.flight.start()
    await ticks(5)
    check(fx.resets==1,"pool_reset: take-off: the emitters begin anew")
    fx.left.clear()
    await ticks(240)
    check(game.flight.active and fx.left.is_empty(),"pool_reset: in flight there is neither dust nor exhaust")
    for i in int(fx.dust.life*120.0 if fx.dust!=null else 300.0)+240: await physics_frame
    check(fx.get_children().all(func(pool: Node3D) -> bool: return not pool.visible),"pool_reset: what was in the air has faded during the flight")
    fx.resets = 0
    game.flight.stop()
    await ticks(5)
    check(fx.resets==1,"pool_reset: landing: the emitters begin anew")
    game._teleport(car.global_position,0.0)
    await ticks(120)
    check(fx.of(false).is_empty()!=fuming and fx.left.all(func(puff: Dictionary) -> bool: return puff.place.distance_to(car.global_position)<12.0),"pool_reset: after the landing the exhaust is back: %d puffs" % fx.left.size())

func the_light_of_the_day() -> void:
    game.vehicle_fx = fx
    for row: Array in [["a summer day",false,0.0,0.85,Fx.SUNLIT],["night",true,0.0,0.0,0.5],["a night in a blizzard",true,1.0,0.0,0.55]]:
        game.day_night.enabled = row[1]
        game.day_night.advance(2.0,row[2])
        for pool: Fx.Pool in [fx.dust,fx.exhaust]:
            if pool==null: continue
            var day: Vector3 = pool.node.material_override.get_shader_parameter("day")
            check(day.y>=row[3] and maxf(day.x,maxf(day.y,day.z))<=row[4],"the puffs do not shine: %s, %s at %s" % [pool.node.name,row[0],day])
    game.day_night.enabled = false
    game.day_night.advance(2.0,0.0)

func far_origin_visible() -> void:
    check(fx.global_transform==Transform3D.IDENTITY and game.get_node("VehicleFx").global_transform==Transform3D.IDENTITY,"far_origin_visible: the puffs are in world space")
    check(MobileQuality.kept_nodes(game).has(fx),"far_origin_visible: a phone keeps them at any distance")
    for pool: Fx.Pool in [fx.dust,fx.exhaust]:
        if pool==null: continue
        check(MAP.all(func(place: Vector3) -> bool: return pool.node.multimesh.custom_aabb.grow(-3.0).has_point(place)),"far_origin_visible: the bounds of %s hold the whole map" % pool.node.name)
    for part: GeometryInstance3D in game.get_node("VehicleFx").get_children():
        check(part.visibility_range_end==0.0 and part.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"far_origin_visible: %s has no range and no shadow" % part.name)

func twenty_rounds() -> void:
    var counts := []
    for turn_of in 21:
        game._set_eight_variant(turn_of%2)
        await ticks(4)
        game.flight.start()
        await ticks(4)
        game.flight.stop()
        game._teleport(Vector3(8,ground(Vector2(8,-5))+0.9,-5),0.0)
        await ticks(4)
        game._set_eight_variant(-1)
        game._teleport(Vector3(8,ground(Vector2(8,-5))+0.64,-5),0.0)
        await ticks(4)
        if turn_of==0 or turn_of==20: counts.append([Performance.get_monitor(Performance.OBJECT_NODE_COUNT),Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),fx.get_child_count()])
    check(counts[0][0]==counts[1][0] and counts[0][2]==counts[1][2] and counts[1][1]<=counts[0][1],"twenty rounds of van, 8x8, flight, landing: nodes, resources and pools %s, then %s" % counts)
