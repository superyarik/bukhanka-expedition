extends SceneTree
var game: Node3D
var car: Vehicle
var failed := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, label: String) -> void:
    print(("PASS " if yes else "FAIL ")+label)
    failed += int(not yes)

func ticks(n: int) -> void:
    for frame in n:
        await physics_frame

func park(x: float,z: float,yaw := PI) -> void:
    game._teleport(Vector3(x,game.course.sample(x,z)+0.62,z),yaw)
    await ticks(75)

func use() -> void:
    var e := InputEventKey.new()
    e.physical_keycode = KEY_U
    e.pressed = true
    Input.parse_input_event(e)
    await ticks(7)
    e = InputEventKey.new()
    e.physical_keycode = KEY_U
    Input.parse_input_event(e)
    await ticks(9)

func bounds_in(root: Node3D, host: Node3D) -> AABB:
    var have := false
    var bounds := AABB()
    for part in root.find_children("*","MeshInstance3D",true,false):
        var mesh := part as MeshInstance3D
        var local := host.global_transform.affine_inverse() * mesh.global_transform
        var piece: AABB = local * mesh.get_aabb()
        bounds = bounds.merge(piece) if have else piece
        have = true
    return bounds

func _probe() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    var garage := game.get_node_or_null("GarageFleet")
    check(garage != null,"main release includes a garage fleet")
    if garage == null:
        quit(1)
        return
    check(game.course.exploration_places().filter(func(p: Dictionary) -> bool: return String(p.id).begins_with("garage_")).size()==2,"both garages appear on the map")
    check(garage.parked.size()==6 and garage.parked.all(func(n: Node3D) -> bool: return n is StaticBody3D and n.get_child_count()>1),"three modeled vehicles with colliders in each garage")
    await use()
    check(garage.active_id==0,"switch hotkey cannot change vans outside garages")
    var shades := {}
    for id in [1,2,3]:
        # Include the rail-station garage in the real switch sequence.
        var index: int = (id-1)+(3 if id==2 else 0)
        var at: Vector2 = garage.approach(index)
        await park(at.x,at.y)
        check(game.car.get_wheel_contact_count()==4,"trim %d: apron has firm wheel contact" % id)
        if id==1:
            car.linear_velocity = Vector3(0,0,-3.5)
            await use()
            check(garage.active_id==0,"cannot switch while moving")
            await park(at.x,at.y)
        await use()
        check(garage.active_id==id and game.car==car,"U switches into garage trim %d without a second active chassis" % id)
        check(garage.parked[index].get_meta("trim")!=id,"parked bay receives the previous van instead of a duplicate")
        var paint := Color.BLACK
        for mesh in game.body_art.find_children("*","MeshInstance3D",true,false):
            for i in mesh.mesh.get_surface_count():
                var m := mesh.get_active_material(i) as StandardMaterial3D
                if m != null and m.resource_name=="olive":
                    paint = m.albedo_color
                    break
            if paint != Color.BLACK: break
        shades[paint] = true
        var gear := game.body_art.get_node_or_null("FleetGear") as Node3D
        var rack_height := 0.0
        if id==2:
            check(gear!=null and gear.visible and gear.has_node("RoofRack") and gear.has_node("FrontBullbar") and gear.has_node("RearCarrier/RearSpare"),"orange Expedition has all requested geometric fittings")
            rack_height = gear.get_node("RoofRack").scale.y
        elif id==3:
            var has_split := false
            for mesh in game.body_art.find_children("*","MeshInstance3D",true,false):
                for i in mesh.mesh.get_surface_count():
                    var m := mesh.get_active_material(i) as StandardMaterial3D
                    if m != null and m.resource_name=="olive" and m.albedo_texture!=null:
                        var im := m.albedo_texture.get_image()
                        has_split = not im.get_pixel(1,18).is_equal_approx(im.get_pixel(1,242))
            check(has_split,"Mint has different upper and lower body colors on the original shape")
        await park(0.0,12.0)
        Input.action_press("toggle_flight")
        await ticks(2)
        Input.action_release("toggle_flight")
        await ticks(245)
        check(game.flight.active and game.flight.altitude()>2.0 and game.flight.fx.visible and game.flight.ignition()==1.0 and car.wheel_array.all(func(w: Wheel) -> bool: return absf(w.wheel_node.global_basis.x.normalized().y)>0.95),"trim %d: flight folds wheels flat and enables thrusters" % id)
        if id==2:
            check(gear.get_node("RoofRack").scale.y<rack_height and gear.get_node("RearCarrier").position.y>0.08 and garage.bboxes.all(func(n: CollisionShape3D) -> bool: return n.disabled),"Expedition tucks rack and spare for flight, disabling extended collision")
        game.flight.stop()
        await park(290.0,185.0)
        await ticks(97)
        check(game.drift.active and game.drift.wing.visible and car.front_left_wheel.wheel_node.scale.x>1.30 and car.wheel_array.all(func(w: Wheel) -> bool: return w.wheel_node.visible),"trim %d: drift deploys on all four visible wheels" % id)
        if id==2:
            var wing_box := bounds_in(game.drift.wing,game.body_art)
            var roof_box := bounds_in(gear.get_node("RoofRack"),game.body_art)
            var guard_box := bounds_in(gear.get_node("FrontBullbar"),game.body_art)
            var splitter_box := bounds_in(game.drift.splitter,game.body_art)
            check(not wing_box.intersects(roof_box) and not guard_box.intersects(splitter_box),"drift wing and splitter physically clear Expedition fittings when deployed")
        await park(228.0,-216.0)
        game.set_mode(2,false)
        Input.action_press("Throttle")
        for t in 1400:
            await physics_frame
            if car.position.z>-190.0: break
        Input.action_release("Throttle")
        check(not game.drift.active and game.grime.level>0.20,"trim %d: actual mud drive builds grime after exiting drift" % id)
        if id==2:
            check(garage.bboxes.all(func(n: CollisionShape3D) -> bool: return not n.disabled),"Expedition restores full collision after leaving transformation")
        check(game.grime.paint_passes.all(func(m: StandardMaterial3D) -> bool: return m.next_pass==game.grime.coat),"trim %d: all painted and equipped surfaces get actual grime pass" % id)
        if id!=1:
            await park(253.0,-196.0)
            Input.action_press("Brakes")
            await ticks(790)
            Input.action_release("Brakes")
            check(game.grime.level<0.001,"trim %d: a full wash removes all grime" % id)
        else:
            await park(-372.0,-116.7)
            check(game.grime.level>0.20,"leaving mud does not automatically clean the parked trim")
    check(shades.size()==3,"all three distinct body palettes are applied")
    var grey_slot: int = garage.slots.find(1)
    var back: Vector2 = garage.approach(grey_slot)
    await park(back.x,back.y)
    await use()
    check(garage.active_id==1 and game.grime.level>0.20,"returning to previously dirty trim restores its own grime")
    await park(253.0,-196.0)
    Input.action_press("Brakes")
    await ticks(790)
    Input.action_release("Brakes")
    check(game.grime.level<0.001,"gray trim also washes completely after retrieving it")
    if game.touch_ui:
        check(is_instance_valid(game.garage_button),"touch has a garage exchange button")
    quit(int(failed != 0))
