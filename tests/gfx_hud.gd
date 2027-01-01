extends SceneTree
## The maps keep their still part (paper, roads, places, stops) in a picture that is drawn only when it
## changes; the arrow, the trailers and the dash lines go on top every frame. The HUD writes the tach and
## the speed no more than 15 times a second. Run with --fixed-fps 120.
var game: Node3D
var small: Control
var large: Control
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func frames(n: int) -> void:
    for i in n:
        await process_frame

## The draws of the paper of a map since `before`, after it had the time to redraw.
func drawn(map: Control, before: int) -> int:
    await frames(3)
    return map.paper_draws-before

func _run() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    await frames(30)
    small = game.free_map
    large = game.expanded_map
    if not "paper_draws" in small:
        check(false,"the map counts the draws of its still part")
        print("GFX HUD failures=",failures)
        quit(1)
        return
    await _driving()
    await _changes()
    await _large_map()
    await _window()
    await _trailer()
    await _run_mode()
    await _instruments()
    await _lines()
    print("GFX HUD failures=",failures)
    quit(int(failures!=0))

func _driving() -> void:
    var before: int = small.paper_draws
    var from: Vector2 = small.point
    Input.action_press("Throttle")
    await frames(240)
    Input.action_release("Throttle")
    check(before>0 and small.paper_draws==before,"240 frames of driving draw no paper (%d, then %d)" % [before,small.paper_draws])
    check(small.point.distance_to(from)>2.0,"and the van did move")
    check(large.paper_draws==0,"the closed large map has drawn no paper (%d)" % large.paper_draws)

func _changes() -> void:
    var before: int = small.paper_draws
    small.discovered["ford"] = true
    check(await drawn(small,before)==1,"a found place draws the paper once")
    game.set_process(false) # it would hand the real taxi, haul and bus back every frame
    before = small.paper_draws
    small.set_taxi(game.taxi.stops,0)
    check(await drawn(small,before)==1,"the taxi draws it once")
    small.set_taxi(game.taxi.stops,0)
    check(await drawn(small,before)==1,"the same taxi again draws nothing")
    before = small.paper_draws
    small.set_bus({"line":PackedVector2Array([Vector2(0,0),Vector2(100,100)]),"stops":PackedVector2Array([Vector2(50,50)]),"done":0,"next":Vector2(100,100),"color":Color.RED})
    check(await drawn(small,before)==1,"the bus draws it once")
    before = small.paper_draws
    small.set_haul(Vector2(200,200))
    check(await drawn(small,before)==1,"the haul draws it once")
    before = small.paper_draws
    small.set_haul(Vector2(200,200))
    small.set_taxi(game.taxi.stops,0)
    check(await drawn(small,before)==0,"nothing new, nothing drawn")
    before = small.paper_draws
    small.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
    check(await drawn(small,before)==1,"back from the background the paper is drawn again")
    small.set_taxi([],-1)
    small.set_bus({})
    small.set_haul(null)
    game.set_process(true)
    await frames(3)

func _large_map() -> void:
    game.set_process(false)
    large.set_haul(Vector2(300,300))
    large.set_haul(null) # what the game hands it, so that nothing changes when the game goes on
    large.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
    check(await drawn(large,0)==0,"changes of the closed large map draw nothing")
    game.set_process(true)
    game._show_map(true)
    check(await drawn(large,0)==1,"opening it draws its paper once")
    var before: int = large.paper_draws
    await frames(120)
    check(large.paper_draws==before,"and 120 open frames draw no more (%d)" % (large.paper_draws-before))
    game.set_process(false)
    large.set_haul(Vector2(-300,300))
    check(await drawn(large,before)==1,"a change while it is open draws it once")
    large.set_haul(null)
    await frames(3)
    game.set_process(true)
    game._show_map(false)
    await frames(3)
    before = large.paper_draws
    game._show_map(true)
    check(await drawn(large,before)==0,"opened again with nothing new it draws nothing")
    game._show_map(false)

## The picture is as large as the map is in the pixels of the screen, so its lines and text stay sharp.
func _window() -> void:
    var was := root.size
    var before: int = small.paper_draws
    root.size = Vector2i(1920,1080)
    check(await drawn(small,before)==1,"another window size draws the paper once")
    var scale := (root.get_final_transform()*small.get_global_transform_with_canvas()).get_scale()
    var pixels: Vector2 = small.size*scale
    var picture := Vector2(small.paper.size)
    check(scale.x>1.9 and picture.x>=pixels.x and picture.y>=pixels.y and picture.x<=pixels.x+2.0 and picture.y<=pixels.y+2.0,"the picture has the pixels of the screen (%s for %s)" % [picture,pixels])
    root.size = was
    await frames(3)

func _trailer() -> void:
    var rig: Node = game.trailer_rig
    var trailer: RigidBody3D = rig.trailers[0]
    check(rig.attached==null and small.trailer_marks.size()==rig.trailers.size(),"every parked trailer is on the map (%d)" % small.trailer_marks.size())
    trailer.freeze = true
    trailer.global_position += Vector3(150,0,-200)
    var there: Vector2 = small._at(Vector2(trailer.global_position.x,trailer.global_position.z))
    await frames(2) # one frame processed and drawn
    check(Array(small.trailer_marks).any(func(p: Vector2) -> bool: return p.distance_to(there)<0.01),"a trailer that moved is at its new place in the next frame")
    rig.park_home(trailer)
    trailer.freeze = false

func _run_mode() -> void:
    game._new_run()
    await frames(3)
    check(game.route_map.visible and not small.visible,"a timed run shows the route map")
    game._open_world()
    await frames(30)
    var before: int = small.paper_draws
    await frames(60)
    check(small.visible and not game.route_map.visible and small.paper_draws==before,"free roam shows the map again and draws it no further (%d)" % (small.paper_draws-before))

func _instruments() -> void:
    Input.action_press("Throttle")
    var tach := 0
    var speed := 0
    var words: String = game.tach_text.text
    var number: String = game.speed_display.text
    for i in 360: # three seconds
        await process_frame
        tach += int(game.tach_text.text!=words)
        speed += int(game.speed_display.text!=number)
        words = game.tach_text.text
        number = game.speed_display.text
    Input.action_release("Throttle")
    check(tach>3 and tach<=45,"the tach is written no more than 15 times a second (%d in 3 s)" % tach)
    check(speed>0 and speed<=45,"so is the speed (%d in 3 s)" % speed)

## A line that is another word for a moment is shaped and drawn anew in each frame. A phone wants that of one line at
## the wheel, see docs/graphics/performance-0.46.md.
func _lines() -> void:
    var place: Vector2 = game.garage.GARAGES[1]+Vector2(0,-9)
    game._teleport(Vector3(place.x,game.course.sample(place.x,place.y)+0.9,place.y),PI)
    game.camera_mode = game.DRIVER_MODE
    await frames(240)
    var draws := {}
    for line: String in ["camera_help","hint","haul_label","info","timer"]:
        draws[line] = 0
        game[line].draw.connect(func() -> void: draws[line] += 1)
    await frames(60)
    check("ГАРАЖ" in game.hint.text and "ракурс" in game.camera_help.text,"in the garage, at the wheel: «%s», «%s»" % [game.hint.text,game.camera_help.text])
    var seen := draws.duplicate()
    if game.touch_ui:
        check(seen.camera_help>=55,"the help line at the wheel of a phone is drawn in each frame (%d of 60)" % seen.camera_help)
        seen.erase("camera_help")
    check(seen.values().max()<=5,"the lines of a van that stands are not drawn again: %s in 60 frames" % seen)
