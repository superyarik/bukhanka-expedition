extends SceneTree
var game: Node3D
var fails := 0

func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    fails += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func park(x: float, z: float, yaw: float = 0.0) -> void:
    game._teleport(Vector3(x,game.course.sample(x,z)+0.64,z),yaw)
    await ticks(75)

func _initialize() -> void:
    call_deferred("_probe")

func _probe() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    var spray: Node = game.get_node_or_null("WheelWetSpray")
    check(spray != null, "main game integrates wet contact spray")
    if spray == null:
        quit(1)
        return
    var car: Vehicle = game.car
    await park(468.0,65.0)
    check(car.get_wheel_contact_count()==4,"real fork crossing, four physical contacts")
    spray.clear()
    game._update_mud(.08)
    check(spray.water_count==0 and spray.mud_count==0,"parked in water no spray")
    for w: Wheel in car.wheel_array:
        w.spin=0.0
    car.throttle_input=0.0
    car.linear_velocity=Vector3(0,0,-6)
    game._update_mud(.1)
    check(spray.water_count>=25 and spray.foam_count>=4 and spray.mud_count==0,"coasting on submerged contact creates liquid fans and foamy wake")
    check(spray.get_node("WaterDrops").multimesh.visible_instance_count==spray.water_count,"water writes live particles into rendered multimesh")
    check(absf(spray.last_water_origin.y-game.course.ford_water_y())<.05,"water appears at visible surface, not riverbed")
    check(spray.last_water_velocity.z>0.0 and spray.last_water_velocity.y>0.0,"water launches up and behind moving wheels")
    spray.clear()
    car.linear_velocity=Vector3(0,0,6)
    game._update_mud(.1)
    check(spray.last_water_velocity.z<0.0,"reverse flips splash direction")
    var worldpos: Vector3 = spray.last_water_origin
    car.position+=Vector3(50,0,0)
    check(spray.global_position.distance_to(Vector3.ZERO)<.001 and worldpos.distance_to(spray.last_water_origin)<.001,"effect stays in world space")
    spray.advance(2.0)
    check(spray.water_count==0 and spray.foam_count==0,"water drops and ripples expire")
    await park(228.0,-199.0,PI)
    check(car.wheel_array.all(func(w: Wheel) -> bool: return w.surface_type=="WetClay" and w.is_colliding()),"real mud pit surface under all wheels")
    car.linear_velocity=Vector3(0,0,3)
    car.throttle_input=0
    for w: Wheel in car.wheel_array:
        w.spin=3.0/w.tire_radius
    game._update_mud(.1)
    var roll: int = spray.mud_count
    check(roll>=12 and spray.water_count==0,"rolling in wet clay throws brown droplets even without spin")
    spray.clear()
    for w: Wheel in car.wheel_array:
        w.spin=10.0/w.tire_radius
    game._update_mud(.1)
    check(spray.mud_count>roll and spray.get_node("WetMudClods").multimesh.visible_instance_count==spray.mud_count,"wheel overspin strengthens visible wet clods")
    await park(468.0,84.0)
    car.linear_velocity=Vector3(0,0,-7)
    game._update_mud(.10)
    check(spray.water_count==0 and spray.mud_count==0,"dry ford approach does not splash")
    await park(468.0,65.0)
    car.set_eight_by_eight(0)
    await ticks(80)
    spray.clear()
    car.linear_velocity=Vector3(0,0,-6)
    game._update_mud(.1)
    check(car.get_wheel_contact_count()==8 and spray.water_sources==8,"all eight physical contacts produce liquid spray")
    for i in 35:
        game._update_mud(.1)
    check(spray.water_count<=spray.get_node("WaterDrops").multimesh.instance_count and spray.foam_count<=spray.get_node("FoamRipples").multimesh.instance_count,"world-space pools remain bounded under sustained load")
    car.set_eight_by_eight(-1)
    await park(468.0,51.5,PI)
    game.set_mode(2,false)
    var water_before: int = spray.total_water
    Input.action_press("Throttle")
    for i in 720:
        await physics_frame
        if car.position.z>68.0:
            break
    Input.action_release("Throttle")
    check(car.position.z>67.0 and spray.total_water>water_before+36,"actual driven crossing from dry bank makes water splash")
    await park(228.0,-216.0,PI)
    var mud_before: int = spray.total_mud
    Input.action_press("Throttle")
    for i in 950:
        await physics_frame
        if car.position.z>-193.0:
            break
    Input.action_release("Throttle")
    check(car.position.z>-196.0 and spray.total_mud>mud_before+36,"actual driven crossing into wet clay makes brown clods")
    print("WET_SPRAY failures=",fails)
    quit(int(fails!=0))
