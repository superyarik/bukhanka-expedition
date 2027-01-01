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

## What a van does on a slope of 20 % in five seconds with the map or the menu «Графика» open, in metres up the
## slope. `key` is held all the time, "" lets go of the brake just before.
func rolled_under(panel: String, vehicle: String, key: String) -> float:
    var eight := vehicle=="8x8"
    game._set_eight_variant(0 if eight else -1)
    await park("Dirt",0.20,DrivingAssist.SIMULATOR if vehicle=="«Симулятор»" else DrivingAssist.EXPEDITION)
    if vehicle=="with a trailer":
        var rig: Node3D = game.trailer_rig
        var tow: RigidBody3D = rig.trailers[3]
        var up := platform.global_basis
        tow.global_transform = Transform3D(up,car.global_position-up.z*(rig.LENGTHS[3]+rig.hitch_offset().z))
        PhysicsServer3D.body_set_state(tow.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,tow.global_transform)
        rig._connect_hitch(tow)
        await ticks(60)
    if key!="Brakes":
        Input.action_release("Brakes")
    if not key.is_empty():
        Input.action_press(key)
    var at := car.global_position
    if panel=="menu":
        game._show_graphics(true)
    else:
        game._show_map(true)
    await ticks(600)
    var way := climbed(at)
    game._show_graphics(false)
    game._show_map(false)
    for action in ["Brakes","Handbrake"]:
        Input.action_release(action)
    if vehicle=="with a trailer":
        check(is_instance_valid(game.trailer_rig.attached),"%s: still coupled" % vehicle)
        game.trailer_rig.detach()
        game.trailer_rig.park_home(game.trailer_rig.trailers[3])
    return way

## A player who reads the menu cannot brake on a phone: the game holds a standing van for him.
func the_menu_holds_the_van() -> void:
    for vehicle: String in ["«Экспедиция»","«Симулятор»","8x8","with a trailer"]:
        var map := await rolled_under("map",vehicle,"Brakes")
        for key: String in ["","Brakes","Handbrake"]:
            var menu := await rolled_under("menu",vehicle,key)
            print("MENU ",vehicle,", ",key if key else "no key",": ",snappedf(menu,0.01)," m, braked under the map ",snappedf(map,0.01)," m")
            check(absf(menu)<=absf(map)+0.1,"%s, %s: the menu holds it on 20 %% as the brake does under the map (%.2f m, %.2f m)" % [vehicle,key if key else "no key",menu,map])
    game._set_eight_variant(-1)

    await park("Dirt",0.20,DrivingAssist.SIMULATOR)
    Input.action_release("Brakes")
    game._show_graphics(true)
    await ticks(60)
    var held := car.brake_input
    game._show_graphics(false)
    await ticks(60)
    check(held==1.0 and car.brake_input==0.0 and car.handbrake_input==0.0,"the brake of the menu is off when it closes (%.2f, then %.2f)" % [held,car.brake_input])
    # Under way it rolls on without gas, and is held when it has come to rest.
    await ticks(120)
    var speed := car.linear_velocity.length()
    game._show_graphics(true)
    await ticks(120)
    check(speed>1.0 and car.brake_input==0.0 and car.linear_velocity.length()>speed,"a van that rolls when the menu opens rolls on (%.1f, then %.1f m/s)" % [speed,car.linear_velocity.length()])
    Input.action_press("Brakes")
    await ticks(2)
    check(car.brake_input==1.0,"and the key of the brake works in the menu")
    await ticks(400)
    Input.action_release("Brakes")
    var at := car.global_position
    await ticks(300)
    check(car.brake_input==1.0 and absf(climbed(at))<0.1,"braked to a stand it stays there without the key (%.2f m)" % climbed(at))
    game._show_graphics(false)
    # In the air there is nothing to hold, and a landing under the menu begins anew.
    await park("Dirt",0.0,DrivingAssist.EXPEDITION)
    Input.action_release("Brakes")
    await ticks(30)
    game._show_graphics(true)
    await ticks(10)
    game.flight.start()
    await ticks(30)
    check(game.flight.active and not game.get("menu_hold"),"no hold in flight")
    game.flight.stop()
    car.linear_velocity = -car.global_basis.z*6.0
    await ticks(10)
    check(not game.flight.active and car.linear_velocity.length()>3.0 and car.brake_input==0.0,"a van that comes down rolling rolls on (%.1f m/s)" % car.linear_velocity.length())
    game._show_graphics(false)
    game._set_assist(DrivingAssist.SIMULATOR) # as before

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

    await the_menu_holds_the_van()

    # The key goes round and the choice is saved.
    await press("cycle_assist")
    check(game.assist.level==DrivingAssist.STROLL and game.mode==1,"I goes round to «Прогулка», 4H")
    var again := DrivingAssist.new()
    again.load_setting(settings)
    check(again.level==DrivingAssist.STROLL,"the choice survives a restart")
    game._set_assist(DrivingAssist.EXPEDITION)
    print("DRIVING_ASSIST failures=",failures)
    quit(int(failures!=0))
