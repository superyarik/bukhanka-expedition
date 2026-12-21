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

func pivots(skin: Node3D) -> Array:
    return [skin.find_child("StockWiperLeft",true,false),skin.find_child("StockWiperRight",true,false)]

func _probe() -> void:
    var game: Node3D = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    var winter := game.get_node("WinterWeather")
    for v in 2:
        game._set_eight_variant(v)
        await ticks(2)
        var skin: Node3D = game.big_body_art[v]
        var pair := pivots(skin)
        check(pair[0] is Node3D and pair[1] is Node3D, "variant %d has two wiper pivots" % v)
        check(skin.find_children("StockWiperLeft*","Node3D",true,false).size()==2 and skin.find_children("StockWiperRight*","Node3D",true,false).size()==2, "variant %d has exactly one pair (no duplicate rig)" % v)
        check(winter.wiper_rigs.has(pair[0]) and winter.wiper_rigs.has(pair[1]), "variant %d pivots are registered with the weather" % v)
        var rests := [pair[0].basis,pair[1].basis]
        winter.toggle()
        await ticks(47)
        check(not pair[0].basis.is_equal_approx(rests[0]) and not pair[1].basis.is_equal_approx(rests[1]), "variant %d wipers sweep in the blizzard" % v)
        winter.toggle()
        await ticks(150)
        check(pair[0].basis.is_equal_approx(rests[0]) and pair[1].basis.is_equal_approx(rests[1]), "variant %d wipers park again" % v)
    var mount: Transform3D = load("res://eight_by_eight_art.gd").wiper_mount(0)
    check(mount.origin.is_finite(), "wiper_mount is defined")
    quit(int(fails != 0))
