extends SceneTree
var game: Node3D
var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func _probe() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    var course: Node = game.course
    var listed: bool = course.exploration_places().any(func(site: Dictionary) -> bool: return site.id == "cardboard")
    check(listed,"cardboard town listed on the free-roam map")
    var town := course.get_node_or_null("CardboardTown")
    check(is_instance_valid(town),"cardboard town is part of the actual game")
    if town == null:
        quit(1)
        return
    check(town.get_node("Buildings").get_child_count() >= 10,"multiple individually crushable structures")
    var first: Area3D = town.get_node("Buildings/StarterHouse")
    var origin := first.global_position
    var car: Vehicle = game.car
    game._teleport(origin+Vector3(0,0.65,-14),PI)
    for i in 45:
        await physics_frame
    check(not first.get_meta("broken"),"approach does not destroy the structure at a distance")
    check(game.found_places.has("cardboard"),"approach discovers the location")
    Input.action_press("Throttle")
    var broke := false
    var panel_started := false
    var rested_z := 0.0
    for i in 1600:
        await physics_frame
        if bool(first.get_meta("broken")) and not broke:
            broke = true
            panel_started = town.get_node("Debris").visible and town.get_node("Debris").multimesh.visible_instance_count > 0
            rested_z = car.position.z
        if car.position.z > origin.z+8.0:
            break
    Input.action_release("Throttle")
    check(broke and rested_z < origin.z+2.0,"real vehicle impact breaks the house before exiting the wall")
    check(panel_started,"impact emitted visible debris")
    check(car.position.z > origin.z+8.0,"the vehicle drove through without getting pinned")
    check(game.free_mode and not game.run.is_finished(),"free roam stays active")
    # A straight-driving van coasts into the next house (Lookout, 19 m down the
    # street). Brake, and give the chips of the last impact their full life.
    Input.action_press("Brakes")
    var broken_count := -1
    var quiet := 0
    for i in 1200:
        await physics_frame
        var now := town.get_node("Buildings").get_children().filter(func(b: Node) -> bool: return bool(b.get_meta("broken"))).size()
        quiet = 0 if now != broken_count else quiet+1
        broken_count = now
        if quiet >= 215:
            break
    Input.action_release("Brakes")
    check(quiet >= 215,"the van settles after the drive-through")
    check(town.get_node("Debris").multimesh.visible_instance_count == 0,"debris is recycled")
    var far := origin+Vector3(0,0,180)
    game._teleport(Vector3(far.x,course.sample(far.x,far.z)+0.7,far.z),PI)
    for i in 45:
        await physics_frame
    check(not bool(first.get_meta("broken")),"driving out of the area allows a replay")
    quit(int(failures != 0))
