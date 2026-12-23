extends SceneTree
## Mud on the body must stay on the same spots of the body skin while the flying van climbs, speeds up,
## banks, brakes and descends. It is judged the way it is drawn: once per frame, after every script
## has moved the van, and with the shader frame exactly as the game left it.
class Watcher extends Node:
    var test
    func _process(_dt: float) -> void:
        test.watch()

const BODY := [Vector3(-0.9,0.0,-2.2),Vector3(0.9,0.0,-2.2),Vector3(-0.9,1.9,2.2),Vector3(0.9,1.9,2.2)]
var game: Node3D
var fails := 0
var skin: Node3D
var seen := Transform3D.IDENTITY # the skin in the frame the mud pattern is drawn in
var seen_van := Transform3D.IDENTITY # the physics body in the same frame
var parked := Transform3D.IDENTITY
var worst := 0.0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, msg: String) -> void:
    print(("PASS " if yes else "FAIL ")+msg)
    fails += int(not yes)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

## How far the body corners sit from where they were, in metres.
func shift(a: Transform3D, b: Transform3D) -> float:
    var far := 0.0
    for p: Vector3 in BODY:
        far = maxf(far,(a*p).distance_to(b*p))
    return far

func watch() -> void:
    if not is_instance_valid(skin):
        return
    var van_from_world: Transform3D = game.grime.coat.get_shader_parameter("van_from_world")
    seen = van_from_world*skin.get_global_transform_interpolated()
    seen_van = van_from_world*game.car.get_global_transform_interpolated()
    worst = maxf(worst,shift(seen,parked))

## Holds the actions for n ticks; returns the largest values seen and the worst slide of the mud.
func fly(n: int, actions: Array) -> Dictionary:
    for action: String in actions:
        Input.action_press(action)
    await process_frame
    worst = 0.0
    var top := {"speed": 0.0,"slowest": INF,"up": 0.0,"down": 0.0,"pitch": 0.0,"bank": 0.0}
    for i in n:
        await physics_frame
        var v: Vector3 = game.flight.velocity
        var flat := Vector2(v.x,v.z).length()
        top.speed = maxf(top.speed,flat)
        top.slowest = minf(top.slowest,flat)
        top.up = maxf(top.up,v.y)
        top.down = maxf(top.down,-v.y)
        top.pitch = maxf(top.pitch,absf(game.flight.flight_pitch))
        top.bank = maxf(top.bank,absf(game.flight.flight_roll))
    await process_frame
    await process_frame
    top.slid = worst
    for action: String in actions:
        Input.action_release(action)
    return top

func fly_and_compare(label: String) -> void:
    skin = game.flight.art
    game.grime.set_grime(0.8)
    await ticks(60)
    await process_frame
    await process_frame
    parked = seen
    check(shift(seen_van,Transform3D.IDENTITY) < 0.002,label+": on the ground the mud is drawn in the van's own frame")
    game.flight.start()
    var t: Dictionary = await fly(360,[])
    check(game.flight.active and t.up > 1.0,label+": the van takes off (%.1f m/s)" % t.up)
    check(t.slid < 0.005,label+": the mud stays put at take-off (slid %.3f m)" % t.slid)
    t = await fly(180,["flight_up"])
    check(t.up > 5.0,label+": the van climbs (%.1f m/s)" % t.up)
    check(t.slid < 0.005,label+": the mud stays put in the climb (slid %.3f m)" % t.slid)
    t = await fly(300,["Throttle"])
    check(t.speed > 20.0 and t.pitch > 0.08,label+": the van speeds up and pitches (%.1f m/s, %.2f rad)" % [t.speed,t.pitch])
    check(t.slid < 0.005,label+": the mud stays put while the van speeds up (slid %.3f m)" % t.slid)
    t = await fly(240,["Throttle","Steer Left"])
    check(t.bank > 0.08,label+": the van banks in the turn (%.2f rad)" % t.bank)
    check(t.slid < 0.005,label+": the mud stays put on the banked body (slid %.3f m)" % t.slid)
    t = await fly(240,["drive_backward"])
    check(t.speed-t.slowest > 10.0 and t.pitch > 0.08,label+": the van brakes and pitches (%.1f to %.1f m/s, %.2f rad)" % [t.speed,t.slowest,t.pitch])
    check(t.slid < 0.005,label+": the mud stays put while the van brakes (slid %.3f m)" % t.slid)
    t = await fly(120,["flight_down"])
    check(t.down > 3.0,label+": the van descends (%.1f m/s)" % t.down)
    check(t.slid < 0.005,label+": the mud stays put in the descent (slid %.3f m)" % t.slid)
    game._teleport(game.course.point_at(0.0)+Vector3.UP*0.63,game.course.yaw_at(0.0))
    await ticks(90)
    await process_frame
    await process_frame
    check(not game.flight.active and shift(seen,parked) < 0.002,label+": after the flight the mud is where it was")

func _probe() -> void:
    game=load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene=game
    var watcher := Watcher.new()
    watcher.test = self
    watcher.process_priority = game.grime.process_priority+1
    root.add_child(watcher)
    await ticks(30)
    game.reset_vehicle()
    await ticks(90)
    await fly_and_compare("van")
    game._set_eight_variant(0)
    await ticks(120)
    await fly_and_compare("8x8 van")
    game._set_eight_variant(1)
    await ticks(120)
    await fly_and_compare("8x8 flatbed")
    quit(int(fails != 0))
