extends SceneTree
## «Прогулка», «Экспедиция», «Симулятор»: hill hold, automatic transfer case, traction control, saving.
const PLATFORM := Vector3(300.0,600.0,0.0)
var game: Node3D
var car: Vehicle
var failures := 0
var platform: StaticBody3D
var level_name := ""

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func press(action: String) -> void:
    Input.action_press(action)
    await ticks(2)
    Input.action_release(action)
    await ticks(2)

## Slope of `grade` under the van, nose uphill, standing on the brake.
func park(surface: String, grade: float, level: int) -> void:
    for action in ["Throttle","Brakes","drive_backward"]:
        Input.action_release(action)
    if is_instance_valid(platform):
        platform.free()
    platform = StaticBody3D.new()
    platform.add_to_group(surface)
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(40.0,0.5,260.0)
    shape.shape = box
    platform.add_child(shape)
    game.add_child(platform)
    platform.global_transform = Transform3D(Basis(Vector3.RIGHT,-atan(grade)),PLATFORM)
    game._set_assist(level)
    level_name = DrivingAssist.NAMES[level]
    var start: Vector3 = platform.global_transform*Vector3(0.0,0.9,-60.0)
    game._teleport(start,PI)
    car.transform = Transform3D(platform.global_transform.basis*Basis(Vector3.UP,PI),start)
    PhysicsServer3D.body_set_state(car.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,car.transform)
    car.previous_global_position = start
    game.set_mode(DrivingAssist.START_MODES[level],false)
    Input.action_press("Brakes")
    await ticks(100)

## Metres travelled up the slope since `from`.
func climbed(from: Vector3) -> float:
    return (car.global_position-from).dot(platform.global_basis.z)

func _probe() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    await ticks(40)
    var settings: String = game.assist.path
    check(game.assist.level==DrivingAssist.EXPEDITION and game.mode==1,"a new player starts in «Экспедиция», 4H")

    var rolled := {}
    for level in 3:
        await park("Dirt",0.20,level)
        var at := car.global_position
        Input.action_release("Brakes")
        await ticks(120)
        var early := climbed(at)
        await ticks(480)
        rolled[level] = [early,climbed(at)]
        print("HOLD ",level_name," after 1 s ",early," after 5 s ",climbed(at))
    check(absf(rolled[0][1])<0.2,"«Прогулка» stands on a 20%% slope without pedals (%.2f m in 5 s)" % rolled[0][1])
    check(absf(rolled[1][0])<0.1 and rolled[1][1]< -0.5,"«Экспедиция» holds briefly, then rolls (%.2f, %.2f m)" % rolled[1])
    check(rolled[2][0]< -0.2,"«Симулятор» rolls at once (%.2f m in 1 s)" % rolled[2][0])

    for level in 2:
        await park("Dirt",0.20,level)
        var at := car.global_position
        Input.action_release("Brakes")
        await ticks(20)
        Input.action_press("Throttle")
        var back := 0.0
        for i in 480:
            await physics_frame
            back = minf(back,climbed(at))
        print("START ",level_name," back ",back," up ",climbed(at)," mode ",game.mode)
        check(back> -0.15 and climbed(at)>5.0,"%s: uphill start without rolling back (%.2f m back, %.1f m up)" % [level_name,back,climbed(at)])
    Input.action_release("Throttle")

    await park("Dirt",0.0,0)
    var still := car.brake_input
    Input.action_release("Brakes")
    await ticks(20)
    check(still>0.5 and car.brake_input<0.05,"no hold on level ground")

    # Automatic low range and locks: a clay slope too steep for 4H.
    var got := {}
    for level in 3:
        await park("WetClay",0.36,level)
        Input.action_release("Brakes")
        Input.action_press("Throttle")
        var top: int = game.mode
        for i in 840:
            await physics_frame
            top = maxi(top,game.mode)
        got[level] = top
        print("CLAY ",level_name," mode ",game.mode," top ",top," speed ",car.linear_velocity.length()," shown ",game.info.text)
    check(got[0]>=2,"«Прогулка» engages the low range by itself (mode %d)" % got[0])
    check(got[1]==1 and got[2]==0,"the other levels leave the transfer case alone (%d, %d)" % [got[1],got[2]])

    await park("Dirt",0.0,0)
    game.set_mode(3,false)
    game.assist.restore_mode = 1
    Input.action_release("Brakes")
    Input.action_press("Throttle")
    var back_at := -1.0
    for i in 1800:
        await physics_frame
        if game.mode==1:
            back_at = i/120.0
            break
    check(back_at>0.0 and not car.rear_axle.differential_locked and game.assist.restore_mode<0,"on an easy road «Прогулка» returns to 4H (%.1f s, %.1f m/s)" % [back_at,car.linear_velocity.length()])
    Input.action_release("Throttle")
    await park("Dirt",0.0,0)
    await press("mode")
    check(game.mode==2 and game.assist.restore_mode==-1,"M still works, and the driver's choice is kept")

    # Traction control and stability follow the level, the 8x8 keeps its own.
    var cuts: Array[float] = []
    var yaws: Array[float] = []
    var on: Array[bool] = []
    for level in 3:
        game._set_assist(level)
        await ticks(3)
        cuts.append(car.traction_control_max_cut)
        yaws.append(car.stability_yaw_strength)
        on.append(car.traction_control_enabled)
    check(cuts[0]>cuts[1] and on==([true,true,false] as Array[bool]),"traction control: strong, moderate, off")
    check(yaws[0]>yaws[1] and yaws[1]>yaws[2],"stability: strong, moderate, minimal")
    check(game.mode==0,"«Симулятор» starts in 2H")
    game._open_world()
    check(game.mode==0,"returning to the base in «Симулятор» keeps 2H")
    game._set_eight_variant(0)
    await ticks(3)
    check(is_equal_approx(car.stability_yaw_strength,yaws[1]),"the 8x8 does not depend on the level")
    game._set_eight_variant(-1)
    await ticks(3)

    # The key goes round and the choice is saved.
    await press("cycle_assist")
    check(game.assist.level==DrivingAssist.STROLL and game.mode==1,"I goes round to «Прогулка», 4H")
    var again := DrivingAssist.new()
    again.load_setting(settings)
    check(again.level==DrivingAssist.STROLL,"the choice survives a restart")
    game._set_assist(DrivingAssist.EXPEDITION)
    print("DRIVING_ASSIST failures=",failures)
    quit(int(failures!=0))
