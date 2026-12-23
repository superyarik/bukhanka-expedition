extends SceneTree
## Both 8×8 take off on H: all eight wheels fold away, four engines spread along the long body,
## Y drops the vehicle and the thrust comes back before the hull touches, H lands it on all
## eight wheels. A trailer or the timed run still block the take-off, and the stock van gets its
## own hover kit back after the swap.
const EightArt = preload("res://eight_by_eight_art.gd")
## Bottom of the 8×8 low physics hull (`lab._make_eight_hull`) in car coordinates.
const HULL_BOTTOM := 0.035
const HULL_CORNERS := [Vector2(-0.81,-2.13),Vector2(0.81,-2.13),Vector2(-0.81,2.13),Vector2(0.81,2.13),Vector2.ZERO]
const STOCK_PODS := [Vector3(-0.80,-0.03,-1.15),Vector3(-0.80,-0.03,1.15),Vector3(0.80,-0.03,-1.15),Vector3(0.80,-0.03,1.15)]
var game
var fleet
var car: Vehicle
var flight
var fails := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, label: String) -> void:
    print(("PASS " if yes else "FAIL ")+label)
    fails += int(not yes)

func ticks(n: int) -> void:
    for frame in n:
        await physics_frame

func press(action: String) -> void:
    Input.action_press(action)
    await ticks(2)
    Input.action_release(action)
    await ticks(3)

func hold(action: String, frames: int) -> void:
    Input.action_press(action)
    await ticks(frames)
    Input.action_release(action)

## The profile from `EightArt.flight_profile`, or {} while the function does not exist.
func profile(variant: int) -> Dictionary:
    var script: GDScript = EightArt
    if not script.get_script_method_list().any(func(m: Dictionary) -> bool: return m.name=="flight_profile"):
        return {}
    return script.call("flight_profile",variant)

func park(at: Transform3D, ride_height: float) -> void:
    game._teleport(at.origin+Vector3.UP*ride_height,at.basis.get_euler().y)
    await ticks(110)
    car.linear_velocity = Vector3.ZERO
    car.angular_velocity = Vector3.ZERO

## Real U at the hangar bay, as the player swaps.
func swap_at_hangar(index: int) -> void:
    await park(fleet.select_transform(index),0.68)
    await press("garage_swap")
    await ticks(60)

func open_ground(height: float) -> Vector3:
    var p := Vector3(289.0,game.course.sample(289.0,157.0)+height,157.0)
    game._teleport(p,PI)
    await ticks(120)
    return p

func ground_at(x: float, z: float) -> float:
    var q := PhysicsRayQueryParameters3D.create(Vector3(x,car.global_position.y+30.0,z),Vector3(x,car.global_position.y-80.0,z),1,[car.get_rid()])
    var hit := car.get_world_3d().direct_space_state.intersect_ray(q)
    return hit.position.y if not hit.is_empty() else game.course.sample(x,z)

## Lowest gap between the 8×8 hull bottom and the ground below its corners and centre.
func hull_clearance() -> float:
    var gap := INF
    for c: Vector2 in HULL_CORNERS:
        var p: Vector3 = car.to_global(Vector3(c.x,HULL_BOTTOM,c.y))
        gap = minf(gap,p.y-ground_at(p.x,p.z))
    return gap

func pod_points() -> Array[Vector3]:
    var found: Array[Vector3] = []
    if not is_instance_valid(flight.fx):
        return found
    for nozzle: Node3D in flight.nozzles:
        found.append((nozzle.get_parent() as Node3D).position)
    return found

func spill_count() -> int:
    return flight.fx.find_children("EngineSpill*","SpotLight3D",true,false).size() if is_instance_valid(flight.fx) else -1

## Visible lights under the car: headlights, tail pool, fog beams, engine spills.
func lights_under_car() -> int:
    return car.find_children("*","Light3D",true,false).filter(func(l: Light3D) -> bool: return l.is_visible_in_tree()).size()

func same_points(found: Array[Vector3], wanted: Array) -> bool:
    if found.size()!=wanted.size():
        return false
    for w: Vector3 in wanted:
        if not found.any(func(f: Vector3) -> bool: return f.distance_to(w)<0.01):
            return false
    return true

## Every wheel is still drawn, but lies flat with its outer face to the ground, on its thruster.
func wheels_flat() -> bool:
    return car.wheel_array.all(func(w: Wheel) -> bool:
        var axle: Vector3 = w.wheel_node.global_basis.x.normalized()*signf(w.position.x)
        var at: Vector3 = flight.fx.to_local(w.wheel_node.global_position)
        return w.wheel_node.visible and axle.dot(-flight.fx.global_basis.y)>0.99 and flight.pod_home.any(func(p: Vector3) -> bool: return p.distance_to(at)<0.02))

func configured_for(p: Dictionary, art: Node3D) -> bool:
    if p.is_empty() or flight.get("nozzle_face")==null:
        return false
    return flight.art==art and same_points(pod_points(),p.pods) and flight.sweep.size.is_equal_approx(p.sweep) \
        and is_equal_approx(flight.nozzle_face,p.face) and is_equal_approx(flight.nozzle_rim,p.rim)

## Fog lenses are children of the skin at the mounted offsets, and their world position matches
## the skin transform applied to that offset (so they bank with the body).
func fog_lenses_follow(art: Node3D) -> bool:
    var lamps = game.lamps
    var lenses: Array = lamps.fog_front_lenses+[lamps.fog_rear_lens]
    var want: Array = EightArt.lamp_mounts(car.eight_by_eight_variant).fog+[EightArt.lamp_mounts(car.eight_by_eight_variant).fog_rear]
    if art.rotation.is_zero_approx():
        return false
    for i in lenses.size():
        var lens: Node3D = lenses[i]
        if lens.get_parent()!=art or lens.position.distance_to(want[i])>0.001:
            return false
        if lens.global_position.distance_to(art.global_transform*want[i])>0.001:
            return false
    return true

func fly_eight(variant: int) -> void:
    var tag := "v%d: " % variant
    var p := profile(variant)
    var art: Node3D = game.big_body_art[variant] if game.big_body_art.size()>variant else null
    check(car.eight_by_eight_variant==variant and car.wheel_array.size()==8,tag+"U at the hangar bay puts us in the 8×8")
    check(not p.is_empty() and p.pods.size()==8 and p.pods.all(func(q: Vector3) -> bool: return absf(absf(q.x)-1.0)<0.12 and p.pods.any(func(o: Vector3) -> bool: return is_equal_approx(o.z,q.z) and o.x*q.x<0.0))
        and [-1.69,-0.64,0.64,1.69].all(func(z: float) -> bool: return p.pods.any(func(q: Vector3) -> bool: return absf(q.z-z)<0.15)),
        tag+"profile: eight engines at x ±1.0, one at each wheel")
    check(not p.is_empty() and p.get("spills",[]).size()==4 and p.spills.all(func(i: int) -> bool: return i>=0 and i<8),tag+"profile: four of the engines carry a ground light")
    check(not p.is_empty() and p.sweep.x>1.8 and p.sweep.z>4.1 and p.sweep.y>1.6,tag+"profile sweep covers the big body")
    check(configured_for(p,art),tag+"vehicle switch configures the 8×8 profile and its art")
    check(not game.camera_help.text.is_empty() and (game.touch_ui or game.camera_help.text.contains("H — взлёт")),tag+"8×8 key hint lists H — take-off")
    if game.touch_ui:
        game._set_touch_menu(true)
        await ticks(3)
        check(game.flight_button.visible,tag+"touch flight button shows on the 8×8")
        game._set_touch_menu(false)
    var start := await open_ground(0.68)
    check(car.get_wheel_contact_count()==8,tag+"parked on eight wheels before take-off")
    await press("toggle_flight")
    check(flight.active,tag+"H takes off")
    await ticks(360)
    var tucked: bool = flight.gear_tuck>0.97 and wheels_flat()
    check(flight.active and tucked and flight.altitude()>2.0 and car.global_position.y-start.y>2.0,tag+"after 3 s all eight wheels are folded away and the body is above 2 m")
    check(flight.fx.visible and flight.fx.get_parent()==car and same_points(pod_points(),p.get("pods",[])) and flight.thrust_discs.size()==8 and flight.thrust_discs.all(func(n: Node3D) -> bool: return n.visible),
        tag+"eight engines out at the profile points")
    check(spill_count()==4,tag+"exactly four engine ground lights")
    check(is_instance_valid(art) and art.visible and not game.body_art.visible,tag+"only the 8×8 skin is shown in flight")
    # Night with headlights and fog lights: the light budget per object is 8.
    if not game.day_night.enabled:
        await press("toggle_night")
    if not game.lamps.headlights_on:
        game.lamps.set_headlights(true)
    game.lamps.set_fog(true)
    await ticks(240)
    var lit := lights_under_car()
    print(tag,"NIGHT lights=",lit)
    check(game.day_night.blend>0.9 and lit<=8 and lit>=6,tag+"night flight: headlights, fog and engines stay within 8 lights ("+str(lit)+")")
    if game.day_night.enabled:
        await press("toggle_night")
    await ticks(120)
    # A short hop forward, then H lands on new ground.
    await hold("Throttle",90)
    await ticks(30)
    Input.action_press("Steer Left")
    await ticks(90)
    var tilted := is_instance_valid(art) and not art.rotation.is_zero_approx()
    check(tilted,tag+"the 8×8 skin banks with the flight attitude")
    check(fog_lenses_follow(art),tag+"fog lenses keep their offsets relative to the banked skin")
    Input.action_release("Steer Left")
    await press("toggle_flight")
    check(flight.landing,tag+"H starts the automatic landing")
    await ticks(720)
    var landed := car.global_position
    check(not flight.active and not car.freeze and car.is_physics_processing() and car.get_wheel_contact_count()==8,tag+"6 s after H it stands on all eight wheels")
    check(car.wheel_array.all(func(w: Wheel) -> bool: return w.wheel_node.visible) and not flight.fx.visible and is_instance_valid(art) and art.rotation.is_zero_approx(),
        tag+"wheels back, engines away, skin level")
    check(Vector2(landed.x-start.x,landed.z-start.z).length()>3.0,tag+"landed away from the take-off point")
    await ticks(360)
    check(Vector2(game.last_safe.x-landed.x,game.last_safe.z-landed.z).length()<2.0,tag+"eight contacts after landing renew the recovery point")
    # Second take-off, climb, cut the engines.
    await press("toggle_flight")
    await ticks(240)
    await hold("flight_up",475)
    await ticks(85)
    var from := car.global_position
    await press("flight_cut_engines")
    await ticks(31)
    check(flight.active and flight.engine_cut and not flight.drop_flare and car.global_position.y<from.y-0.18,tag+"Y cuts the engines into free fall")
    check(flight.thrust_discs.all(func(n: Node3D) -> bool: return not n.visible),tag+"thrust jets off during the fall")
    var fastest := 0.0
    var ignition := -1.0
    var restored := false
    var lowest_hull := INF
    var terminal := -INF
    for i in 900:
        await physics_frame
        if not flight.active:
            break
        lowest_hull = minf(lowest_hull,hull_clearance())
        terminal = float(flight.velocity.y)
        fastest = minf(fastest,terminal)
        if flight.drop_flare and ignition<0.0:
            ignition = float(flight.altitude())
        restored = restored or (flight.drop_flare and flight.engine_power>0.9)
    for i in 120:
        await physics_frame
        lowest_hull = minf(lowest_hull,hull_clearance())
    print(tag,"DROP fastest=",fastest," ignite=",ignition," last_speed=",terminal," lowest_hull=",lowest_hull)
    check(fastest<-11.0 and ignition>2.0 and restored,tag+"real free fall, then the thrust comes back near the ground")
    check(not flight.active and absf(terminal)<1.2 and lowest_hull>0.30,tag+"gentle touchdown, the hull never touches the ground")
    check(car.get_wheel_contact_count()==8 and car.wheel_array.all(func(w: Wheel) -> bool: return w.wheel_node.visible),tag+"after the fall it stands on all eight wheels")

func _probe() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    flight = game.flight
    fleet = game.get_node_or_null("MountainFleet")
    await ticks(60)
    check(not profile(-1).is_empty() and same_points(pod_points(),profile(-1).pods) and spill_count()==4 and profile(-1).get("spills",[]).size()==4,"stock profile from EightArt drives the stock hover kit with four engines and four ground lights")

    await swap_at_hangar(0)
    await fly_eight(0)

    # With a trailer the take-off stays blocked.
    var rig = game.trailer_rig
    var trailer: RigidBody3D = rig.trailers[0]
    var forward: Vector3 = trailer.global_basis.z
    var hitch: Vector3 = rig.tongue(trailer)+forward*absf(rig.hitch_offset().z)
    hitch.y = game.course.sample(hitch.x,hitch.z)+0.68
    game._teleport(hitch,atan2(-forward.x,-forward.z))
    await ticks(110)
    await press("trailer_hitch")
    check(rig.attached==trailer,"8×8 couples the trailer")
    await press("toggle_flight")
    check(rig.attached==trailer and not flight.active and car.eight_by_eight_variant==0,"8×8 with a trailer refuses H")
    await press("trailer_hitch")

    # Roofs: no take-off under the hangar vault. Flying in low through the portal is fine, and
    # the ridge above the vault never reads as ground, so the 8×8 lands inside on eight wheels.
    var floor_y: float = game.course.sample(489.6,341.0)
    game._teleport(Vector3(489.6,floor_y+0.68,341.0),-PI*0.5)
    await ticks(120)
    await press("toggle_flight")
    check(not flight.active and not car.freeze and car.get_wheel_contact_count()==8 and String(game.message.text).contains("крыш"),"8×8 under the hangar vault refuses H with a notice")
    game._teleport(Vector3(460.0,game.course.sample(460.0,341.0)+0.68,341.0),-PI*0.5)
    await ticks(120)
    await press("toggle_flight")
    await ticks(300)
    check(flight.active and flight.gear_tuck>0.97,"8×8 takes off just outside the portal")
    await hold("Throttle",200)
    await ticks(120)
    var inside := car.global_position
    print("VAULT inside=",inside," floor=",floor_y," altitude=",flight.altitude())
    check(flight.active and inside.x>482.0 and inside.y<floor_y+4.5 and flight.altitude()<4.0,"flies in under the vault ceiling without being pushed into it")
    await press("toggle_flight")
    await ticks(720)
    check(not flight.active and car.get_wheel_contact_count()==8 and car.global_position.x>480.0 and absf(car.global_position.y-floor_y-0.63)<0.2,
        "lands inside the vault on all eight wheels")

    # E in mid-air: the timed run takes the stock van, so the 8×8 wheels and skin are put back first.
    await open_ground(0.68)
    await press("toggle_flight")
    await ticks(300)
    Input.action_press("Throttle")
    Input.action_press("Steer Left")
    await ticks(60)
    var skin: Node3D = game.big_body_art[0]
    var banked: bool = flight.gear_tuck>0.97 and not skin.rotation.is_zero_approx()
    await press("switch_mode")
    Input.action_release("Steer Left")
    Input.action_release("Throttle")
    check(banked and not game.free_mode and car.eight_by_eight_variant<0 and not flight.active,"E in flight starts the timed run in the stock van")
    check(skin.rotation.is_zero_approx() and not skin.visible and car.eight_by_eight_wheels.all(func(w: Wheel) -> bool: return not w.wheel_node.visible and not w.is_processing()),
        "the 8×8 skin is level and its eight wheels are put away")
    check(car.wheel_array.size()==4 and car.wheel_array.all(func(w: Wheel) -> bool: return w.wheel_node.visible and w.is_processing()),"the stock van has its own four wheels back")
    check(configured_for(profile(-1),game.body_art),"the timed run restores the stock flight profile")
    await press("toggle_flight")
    check(not flight.active,"timed run refuses H")
    await press("switch_mode")
    check(game.free_mode,"E returns to free driving")

    await swap_at_hangar(1)
    await fly_eight(1)

    # Back into the stock van: its own profile, and its flight as in tests/flight.gd.
    await swap_at_hangar(fleet.RETURN_TO_STOCK)
    check(car.eight_by_eight_variant<0 and car.wheel_array.size()==4,"U at the hangar returns to the stock van")
    var stock := profile(-1)
    check(configured_for(stock,game.body_art) and same_points(pod_points(),STOCK_PODS) and spill_count()==4 and flight.sweep.size.is_equal_approx(Vector3(1.75,1.48,4.0))
        and is_equal_approx(flight.nozzle_face,0.165) and is_equal_approx(flight.nozzle_rim,0.235),"swap back restores the original stock values")
    var launch := await open_ground(0.60)
    await press("toggle_flight")
    await ticks(230)
    check(flight.active and car.freeze and car.global_position.y>launch.y+2.5 and flight.fx.visible and wheels_flat(),"stock van takes off with its four wheels folded")
    var h0 := car.global_position.y
    var z0 := car.global_position.z
    Input.action_press("Throttle")
    Input.action_press("flight_up")
    await ticks(245)
    Input.action_release("flight_up")
    Input.action_release("Throttle")
    check(car.global_position.z>z0+11.0 and car.global_position.y>h0+6.0,"stock van flies forward and climbs")
    Input.action_press("Steer Left")
    await ticks(60)
    check(fog_lenses_follow(game.body_art),"stock van: fog lenses keep their offsets relative to the banked skin")
    Input.action_release("Steer Left")
    await ticks(60)
    await press("toggle_flight")
    await ticks(760)
    check(not flight.active and car.get_wheel_contact_count()==4 and not flight.fx.visible,"stock van lands on four wheels")
    # A roof over the stock van blocks H too: inside a garage bay, then on the open apron.
    var g: Vector2 = game.garage.GARAGES[0]
    game._teleport(Vector3(g.x,game.course.sample(g.x,g.y-4.0)+0.60,g.y-4.0),0.0)
    await ticks(120)
    await press("toggle_flight")
    check(not flight.active and not car.freeze and car.get_wheel_contact_count()==4 and String(game.message.text).contains("крыш"),"stock van under a garage roof refuses H with a notice")
    game._teleport(Vector3(g.x,game.course.sample(g.x,g.y-11.0)+0.60,g.y-11.0),0.0)
    await ticks(120)
    await press("toggle_flight")
    check(flight.active,"on the open apron in front of the garage H works")
    print("EIGHT_FLIGHT failures=",fails)
    quit(int(fails!=0))
