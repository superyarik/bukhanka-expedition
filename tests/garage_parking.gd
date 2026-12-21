extends SceneTree
var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, label: String) -> void:
    print(("PASS " if yes else "FAIL ")+label)
    failures += int(not yes)

func ticks(n: int) -> void:
    for frame in n:
        await physics_frame

func _probe() -> void:
    var game: Node3D = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    var car: Vehicle = game.car
    var garage: Node3D = game.garage
    var space := game.get_world_3d().direct_space_state
    await ticks(5)
    for g: Vector2 in garage.GARAGES:
        var x := g.x+7.0
        var z := g.y
        var y: float = game.course.sample(x,z)
        var roof := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x,y+5.0,z),Vector3(x,y+2.6,z),1))
        check(roof.has("position"),"garage %s: parking bay is covered" % g)
        game._teleport(Vector3(x,game.course.sample(x,z-10.0)+0.62,z-10.0),PI)
        await ticks(60)
        check(garage.candidate(car.position)==-1,"garage %s: parking approach has no swap candidate" % g)
        for t in 1200:
            await physics_frame
            var speed: float = car.linear_velocity.length()
            Input.action_press("Throttle",clampf((2.3-speed)*0.45+0.50,0.12,1.0))
            if speed > 2.4:
                Input.action_press("Brakes",0.30)
            else:
                Input.action_release("Brakes")
            if car.position.z>=z-1.10:
                break
        Input.action_release("Throttle")
        Input.action_press("Brakes")
        Input.action_press("Handbrake")
        await ticks(275)
        print("PARK ",car.position," speed=",car.linear_velocity.length()," wheels=",car.get_wheel_contact_count())
        check(absf(car.position.x-x)<0.6 and absf(car.position.z-z)<1.5 and car.get_wheel_contact_count()==4,
            "garage %s: drives through door and stops inside (got %s)" % [g,car.position])
        check(car.linear_velocity.length()<0.1 and garage.candidate(car.position)==-1,
            "garage %s: stays parked with no swap candidate" % g)
        var before: int = garage.active_id
        var e := InputEventKey.new()
        e.physical_keycode = KEY_U
        e.pressed = true
        Input.parse_input_event(e)
        await ticks(8)
        e = InputEventKey.new()
        e.physical_keycode = KEY_U
        Input.parse_input_event(e)
        await ticks(8)
        check(garage.active_id==before,"garage %s: U does not exchange in parking bay" % g)
        Input.action_release("Brakes")
        Input.action_release("Handbrake")
    quit(int(failures != 0))
