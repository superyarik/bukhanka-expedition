extends Node
## The drive that shader_list.cjs records: whatever draws something new, in the order in which a player is likely to
## meet it. It gets into an exported game through override.cfg in the memory of the page; no package holds it.
## A step that has not done its work is an error, and an error stops the recording.
const Temple = preload("res://lost_temple_layout.gd")
const Summit = preload("res://summit_layout.gd")
var places := {"start":Vector2(2,60),"mill":Vector2(-372,17),"quarry":Vector2(-418,495),"town":Vector2(-81,-289),
    "road":Vector2(0,226),"stone ford":Vector2(468,50),"hangar":Vector2(440,341),"garage":Vector2(-369,-95),"station":Vector2(262,604),
    "top":Summit.TOP,"temple":Vector2(Temple.origin().x,Temple.origin().z+Temple.HALF+2.0)}

var game: Node3D

func _ready() -> void:
    _run.call_deferred()

func _run() -> void:
    await get_tree().process_frame
    game = get_tree().current_scene
    while not game.warmup.done:
        await get_tree().process_frame
    await _wait(2.0)
    await _hold(["Throttle"],4.0)
    await _hold(["Throttle","Steer Left"],2.0)
    await _hold(["Brakes"],1.5)
    _expect(game.car.position.z>15.0,"the van has driven off")
    await _pages()
    await _fly()
    await _switch("toggle_night",game.day_night)
    await _hold(["Throttle"],2.0)
    await _fly()
    _put(places.start,PI)
    await _switch("toggle_winter",game.winter)
    await _hold(["Throttle"],4.0)
    await _switch("toggle_night",game.day_night)
    await _switch("toggle_winter",game.winter)
    for place: String in places:
        for turn in 4:
            _put(places[place],turn*PI/2)
            await _wait(0.5)
            if place=="station" and turn==2:
                _expect(_engine_in_sight() and not _engine().glow.visible,"the steam engine is in sight by day")
            if place=="top" and turn==0:
                _expect(_top_in_sight(),"the top of the rock is in sight by day")
            if place=="road" and turn==3:
                _expect(_far_rock_in_sight(),"the rock is in sight from afar")
            await _all_kinds()
    await _switch("toggle_night",game.day_night)
    for place: String in places:
        for turn in 4:
            _put(places[place],turn*PI/2)
            await _wait(0.8)
            if place=="station" and turn==2:
                _expect(_engine_in_sight() and _engine().glow.visible,"the steam engine is in sight with its lamps at night")
            if place=="top" and turn==0:
                _expect(_top_in_sight(),"the top of the rock is in sight at night")
    await _switch("toggle_night",game.day_night)
    _put(places.start,0.0)
    await _graphics()
    for variant in 2:
        game._set_eight_variant(variant)
        _expect(game.car.eight_by_eight_variant==variant,"8x8 number %d is driven" % variant)
        _put(places.start,0.0)
        await _wait(1.0)
        await _hold(["Throttle"],3.0)
        await _fly()
        await _switch("toggle_night",game.day_night)
        await _switch("toggle_night",game.day_night)
        await _all_kinds()
    await _graphics()
    print("TOUR done")

func _engine() -> Node3D:
    return game.course.get_node("Destinations/SteamEngine")

## The fine model of the steam engine, not the one from afar.
func _engine_in_sight() -> bool:
    return _in_sight(_engine().to_global(Vector3(-5.0,3.6,0.0)),0.0,_engine().CHANGE_M)

## On the top of the rock: its board, and behind it all of the rock and not only what one sees from before the gate.
func _top_in_sight() -> bool:
    return game.chase.global_position.y>Summit.TOP_Y and not Summit.before_gate(game.chase.global_position) and _in_sight(Vector3(Summit.SIGN.x,Summit.TOP_Y+2.1,Summit.SIGN.y),0.0,40.0)

## The rock farther away than the camera sees: only its coarse body is drawn there, with a shader of its own.
func _far_rock_in_sight() -> bool:
    var hit := _first_hit(Summit.FAR_MIDDLE+Vector3.UP*40.0)
    return not hit.is_empty() and String(hit.collider.name).begins_with("Summit") and _in_sight(hit.position,game.chase.far+1.0,INF)

## In the picture, so many metres away and with nothing solid before it.
func _in_sight(what: Vector3, least: float, most: float) -> bool:
    var hit := _first_hit(what)
    var away: float = game.chase.global_position.distance_to(what)
    return game.chase.current and not game.chase.is_position_behind(what) and get_viewport().get_visible_rect().has_point(game.chase.unproject_position(what)) and away>=least and away<=most and (hit.is_empty() or hit.position.distance_to(what)<1.5)

func _first_hit(what: Vector3) -> Dictionary:
    var line := PhysicsRayQueryParameters3D.create(game.chase.global_position,what)
    line.exclude = [game.car.get_rid()]
    return game.get_world_3d().direct_space_state.intersect_ray(line)

## The whole world as the warm-up of an app draws it: what this drive passes by. What is in sight here is drawn with it,
## by day and with both headlamps and each of them alone.
func _all_kinds() -> void:
    game.warmup.queue_free()
    game.warmup = game.ShaderWarmup.new()
    game.add_child(game.warmup)
    game.warmup.brief = false
    game.warmup.add_kinds(game)
    await game._warm_shaders()
    _expect(game.warmup.done and game.warmup.count>20,"the world is drawn")

## What lies over the picture: the map, its other pages and the menu of the graphics. And each camera.
func _pages() -> void:
    await _hold(["full_map"],0.1)
    _expect(game.full_map,"the map is open")
    for page in [0,1,2]:
        game._show_map(true,page)
        await _wait(0.5)
    game._show_map(false)
    game._show_graphics(true)
    _expect(game.graphics_menu.visible,"the menu of the graphics is open")
    await _wait(0.5)
    game._show_graphics(false)
    var cameras := {}
    for turn in 5:
        await _hold(["overview"],0.1)
        cameras[game.camera_mode] = true
        await _wait(0.5)
    _expect(cameras.size()==5 and game.camera_mode==0,"each camera has had its turn")

## To other graphics and back: the change draws what it needs in a way of its own, see graphics_rehearsal.gd.
func _graphics() -> void:
    var own: StringName = game.graphics.choice
    for choice: StringName in [&"balanced" if own==&"mobile" else &"mobile",own]:
        game.apply_graphics(choice)
        await game.graphics.settled
        _expect(game.graphics.choice==choice and game.graphics.profile.id==choice,"the graphics are %s" % choice)
        await _wait(1.0)

func _expect(ok: bool, what: String) -> void:
    if not ok:
        push_error("TOUR: not true: "+what)

func _wait(seconds: float) -> void:
    await get_tree().create_timer(seconds).timeout

func _hold(actions: Array, seconds: float) -> void:
    for action: String in actions:
        Input.action_press(action)
    await _wait(seconds)
    for action: String in actions:
        Input.action_release(action)

func _switch(action: String, what: Variant) -> void:
    var before: bool = what.enabled
    await _hold([action],0.1)
    _expect(what.enabled!=before,action)
    await _wait(3.5)

func _fly() -> void:
    await _hold(["toggle_flight"],0.1)
    _expect(game.flight.active,"the van has taken off")
    await _wait(3.5)
    await _hold(["Throttle"],2.0)
    for attempt in 8: # refused where the ground is too rough: a little further on
        await _hold(["toggle_flight"],0.1)
        while game.flight.active and game.flight.landing:
            await get_tree().process_frame
        if not game.flight.active:
            break
        await _hold(["Throttle"],1.0)
    _expect(not game.flight.active,"the van has landed")
    await _wait(1.0)

func _put(place: Vector2, yaw: float) -> void:
    var down := PhysicsRayQueryParameters3D.create(Vector3(place.x,300,place.y),Vector3(place.x,-100,place.y))
    down.exclude = [game.car.get_rid()]
    var hit := game.get_world_3d().direct_space_state.intersect_ray(down)
    _expect(not hit.is_empty(),"there is ground at %s" % place)
    if not hit.is_empty():
        game._teleport(hit.position+Vector3.UP*0.9,yaw)
