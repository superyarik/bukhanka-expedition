extends SceneTree
# End-to-end fleet swap via the same action as the desktop and touch controls.
var game
var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, label: String) -> void:
    print(("PASS " if yes else "FAIL ") + label)
    failures += int(not yes)

func ticks(n: int) -> void:
    for frame in n:
        await physics_frame

func press(action: String) -> void:
    Input.action_press(action)
    await ticks(2)
    Input.action_release(action)
    await ticks(3)

func swap() -> void:
    if not game.touch_ui:
        await press("garage_swap")
        return
    var e := InputEventScreenTouch.new()
    e.index=5
    e.position=Vector2(618,457)
    e.pressed=true
    root.push_input(e,true)
    await ticks(5)
    e=InputEventScreenTouch.new()
    e.index=5
    e.position=Vector2(618,457)
    e.pressed=false
    root.push_input(e,true)
    await ticks(5)

func park(at: Transform3D, ride_height: float) -> void:
    game._teleport(at.origin + Vector3.UP*ride_height, at.basis.get_euler().y)
    await ticks(110)
    game.car.linear_velocity = Vector3.ZERO
    game.car.angular_velocity = Vector3.ZERO

func _probe() -> void:
    game=load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene=game
    var van: Vehicle=game.car
    var fleet=game.get_node_or_null("MountainFleet")
    check(fleet != null,"main scene adds exactly one mountain fleet")
    if fleet == null:
        quit(1)
        return
    check(game.course.exploration_places().any(func(site:Dictionary)->bool: return String(site.id)=="mountain_hangar"),"mountain hangar appears on map")
    check(fleet.parked.size()==2 and fleet.parked.all(func(n:Node3D)->bool: return n.visible and n is StaticBody3D),"both parked donor models have collision and art")
    var gate: Vector3 = fleet.Layout.root_transform().basis.z
    check(fleet.parked.all(func(pad: Node3D) -> bool:
        var names := pad.find_children("*","Label3D",false,false)
        return names.size()==1 and names[0].global_basis.z.dot(gate)>0.99 and not names[0].double_sided),"the names over the parked vehicles read from the gate and are not mirrored from behind")
    await press("garage_swap")
    check(van.eight_by_eight_variant==-1 and van.wheel_array.size()==4,"U outside hangar does not change standard stock")
    await park(fleet.select_transform(0),0.63)
    check(fleet.candidate(van.global_position)==0,"entry lane reaches the van selection point")
    if game.touch_ui:
        check(game.garage_button.visible,"touch switch is available in mountain hangar")
    await swap()
    await ticks(115)
    check(game.car==van and van.eight_by_eight_variant==0 and van.wheel_array.size()==8 and van.drive_wheels.size()==8,"swap into full van, one chassis, eight live driven wheels")
    check(van.get_wheel_contact_count()>=7 and not fleet.parked[0].visible and fleet.parked[1].visible,"eight-wheel stance with the other model still parked")
    await press("toggle_flight")
    check(not game.flight.active and not van.freeze and van.eight_by_eight_variant==0 and van.wheel_array.size()==8 and String(game.message.text).contains("крыш"),
        "H under the hangar vault is refused with a notice, the 8×8 stays parked")
    await press("mode")
    check(van.drive_wheels.size()==8,"transfer key cannot disable 8x8 drive")
    var start := van.global_position
    Input.action_press("Throttle")
    await ticks(240)
    check(van.global_position.distance_to(start)>2.0,"van drives away under its own power")
    # Out through the portal (the vault starts at x ≈ 478) into open sky, where H works.
    for frame in 900:
        if van.global_position.x<472.0:
            break
        await physics_frame
    Input.action_release("Throttle")
    await ticks(60)
    check(van.global_position.x<474.0,"drives out of the vault")
    await press("toggle_flight")
    check(game.flight.active,"H works again outside the vault")
    await park(fleet.select_transform(1),0.68)
    await swap()
    await ticks(115)
    check(van.eight_by_eight_variant==1 and van.drive_wheels.size()==8 and fleet.parked[0].visible and not fleet.parked[1].visible,"swap into flatbed parks the full van and keeps all eight wheels driven")
    await park(fleet.select_transform(fleet.RETURN_TO_STOCK),0.68)
    await swap()
    await ticks(115)
    check(van.eight_by_eight_variant==-1 and van.wheel_array.size()==4 and game.body_art.visible and fleet.parked.all(func(n:Node3D)->bool: return n.visible),"switchback restores stock and both hangar bays")
    quit(int(failures!=0))
