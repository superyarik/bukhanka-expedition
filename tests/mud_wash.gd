extends SceneTree
var game: Node3D
var fails := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, msg: String) -> void:
    print(("PASS " if yes else "FAIL ")+msg)
    fails += int(not yes)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func park(x: float,z: float) -> void:
    game._teleport(Vector3(x,game.course.sample(x,z)+0.63,z),PI)
    await ticks(48)

func _probe() -> void:
    game=load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene=game
    var course: Node = game.course
    check(course.exploration_places().any(func(site: Dictionary) -> bool: return site.id=="mud_wash"),"mud pit and wash appear on free-roam map")
    var wash := course.get_node_or_null("MudWash")
    if wash == null:
        check(false,"wash exists in the actual game")
        quit(1)
        return
    var car: Vehicle = game.car
    var grime: Node = game.get_node("VanGrime")
    check(grime.coated_surfaces>4 and grime.glass_surfaces>0,"visible mud overlay is attached to paint and wheels, not glazing")
    await park(228.0,-216.0)
    check(grime.level<0.01,"parked outside mud the van stays clean")
    game.set_mode(2,false)
    Input.action_press("Throttle")
    var contact := false
    for i in 1550:
        await physics_frame
        if car.wheel_array.any(func(w: Wheel) -> bool: return w.is_colliding() and w.surface_type=="WetClay"):
            contact = true
        if car.position.z>-185.0: break
    Input.action_release("Throttle")
    check(contact and car.position.z>-198,"vehicle drove into a real muddy contact area")
    check(grime.level>0.24,"driving through mud builds persistent visible dirt")
    check(grime.paint_passes.all(func(m: StandardMaterial3D) -> bool: return m.next_pass==grime.coat),"all chosen exterior surfaces receive the visible dirt shader")
    var dirty: float = grime.level
    await park(243.5,-198.0)
    await ticks(180)
    check(absf(grime.level-dirty)<0.001,"leaving mud does not clean the van by itself")
    await park(253.0,-209.5)
    Input.action_press("Throttle")
    for j in 780:
        await physics_frame
        if car.position.z > -192.8: break
    Input.action_release("Throttle")
    check(car.position.z>-193.1 and not wash.active and absf(grime.level-dirty)<0.01,"passing the arch without stopping does not wash the van")
    await park(253.0,-196.0)
    Input.action_press("Brakes")
    await ticks(155)
    check(wash.active and wash.water_visible() and grime.level<dirty,"parked in bay, wash starts by itself with water and dirt decreases")
    Input.action_release("Brakes")
    await park(243.5,-198.0)
    var residual: float = grime.level
    await ticks(130)
    check(not wash.active and not wash.water_visible() and residual>0.01 and is_equal_approx(grime.level,residual),"interrupted wash stops and leaves partial dirt")
    await park(253.0,-196.0)
    Input.action_press("Brakes")
    await ticks(845)
    Input.action_release("Brakes")
    check(not wash.active and not wash.water_visible() and grime.level<0.001 and wash.completed==1,"full automatic cycle completely cleans and turns the jets off")
    check(is_zero_approx(float(grime.coat.get_shader_parameter("grime"))),"actual renderer receives clean state")
    check(grime.paint_passes.all(func(m: StandardMaterial3D) -> bool: return m.next_pass==null),"clean body no longer submits the second render pass")
    quit(int(fails!=0))
