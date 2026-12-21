extends SceneTree
var fails := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, message: String) -> void:
    print(("PASS " if yes else "FAIL ") + message)
    fails += int(not yes)

func ticks(n: int) -> void:
    for frame in n:
        await physics_frame

func _probe() -> void:
    var game: Node3D = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    var winter := game.get_node("WinterWeather")
    var windscreen: Node3D = game.body_art
    var first := windscreen.find_child("StockWiperLeft",true,false) as Node3D
    var second := windscreen.find_child("StockWiperRight",true,false) as Node3D
    var legacy := windscreen.find_children("WiperMount*","Node3D",true,false)
    check(first != null and second != null and legacy.is_empty(), "windshield contains the single original pair, not procedural duplicates")
    if first == null or second == null:
        quit(1)
        return
    check(winter.wiper_rigs == [first,second] and first.find_children("*","MeshInstance3D",true,false).size()==1 and second.find_children("*","MeshInstance3D",true,false).size()==1, "both visible original meshes are connected to the sweep")
    var rests := [first.transform,second.transform]
    winter.toggle()
    await ticks(47)
    check(not first.transform.is_equal_approx(rests[0]) and not second.transform.is_equal_approx(rests[1]), "both original wipers move in the blizzard")
    check(first.position.is_equal_approx(rests[0].origin) and second.position.is_equal_approx(rests[1].origin), "both stock spindle positions stay fixed")
    winter.toggle()
    await ticks(150)
    check(first.transform.is_equal_approx(rests[0]) and second.transform.is_equal_approx(rests[1]), "the same two wipers park in their original positions")
    check(windscreen.find_children("WiperMount*","Node3D",true,false).is_empty(), "turning off winter does not leave a second pair")
    quit(int(fails != 0))
