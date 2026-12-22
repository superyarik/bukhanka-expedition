extends SceneTree
var game
var car: Vehicle
var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, what: String) -> void:
    print(("PASS " if yes else "FAIL ") + what)
    failures += int(not yes)

func ticks(n: int) -> void:
    for frame in n:
        await physics_frame

func angle() -> float:
    var v := car.global_basis.orthonormalized().transposed()*car.linear_velocity
    return rad_to_deg(atan2(v.x,-v.z))

func arc(action: String, sign_of_turn: float) -> void:
    game._teleport(Vector3(290.0,game.course.sample(290.0,170.0)+0.62,170.0),PI)
    await ticks(120)
    car.linear_velocity = Vector3(0,0,8.0)
    Input.action_press("Throttle")
    Input.action_press(action)
    var consecutive := 0
    var best := 0
    var peak := 0.0
    var worst := 0.0
    for i in 275:
        await physics_frame
        var slide := angle()*sign_of_turn
        peak = maxf(peak,slide)
        worst = maxf(worst,absf(slide))
        if slide >= 20.0 and slide <= 48.0 and car.linear_velocity.length() > 5.0 and car.get_wheel_contact_count() >= 3:
            consecutive += 1
            best = maxi(best,consecutive)
        else:
            consecutive = 0
    for wheel: Wheel in [car.front_left_wheel,car.front_right_wheel]:
        var drawn := rad_to_deg(wheel.rotation.y+wheel.wheel_node.rotation.y)*sign_of_turn
        check(drawn>18.0 and drawn<40.0,"front wheels are drawn turned into the corner (%.0f degrees): %s" % [drawn,action])
    check(car.rear_left_wheel.wheel_node.rotation.y==0.0,"rear wheels are not steered: "+action)
    Input.action_release(action)
    print("NO HANDBRAKE ", action," peak=",peak," sustained frames=",best," worst=",worst)
    check(best>=90 and worst<60.0,"full gas and one steering key sustain a recoverable slide: "+action)
    await ticks(85)
    check(absf(angle())<13.0,"releasing steering straightens the van: "+action)
    Input.action_release("Throttle")

func _probe() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    await arc("Steer Left",1.0)
    await arc("Steer Right",-1.0)
    quit(int(failures!=0))
