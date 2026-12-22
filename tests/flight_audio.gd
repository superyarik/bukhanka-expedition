extends SceneTree
# Drive the actual scene actions. Under a headless driver, instantiate the
# same AudioStreamPlayers as the game and verify their mixer-facing values.
var game
var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, what: String) -> void:
    print(("PASS " if yes else "FAIL ") + what)
    failures += int(not yes)

func ticks(n: int) -> void:
    for frame in n:
        await physics_frame

func press(action: String) -> void:
    Input.action_press(action)
    await ticks(2)
    Input.action_release(action)
    await ticks(2)

func _probe() -> void:
    game=load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene=game
    game._make_audio()
    game._teleport(Vector3(289.0,game.course.sample(289.0,157.0)+0.60,157.0),PI)
    await ticks(60)
    var ride: Vehicle=game.car
    var audible: AudioStreamPlayer=game.motor_sound
    ride.set_physics_process(false)
    ride.motor_rpm=ride.max_rpm*1.08
    await ticks(45)
    var trims := {}
    for trim in 4:
        game.garage.active_id=trim
        game._fit_motor_voice()
        trims[game.boxer_voice.profile.tune]=true
    check(trims.size()==4,"every van colour has its own engine tune")
    game.garage.active_id=0
    var boxer: AudioStream=audible.stream
    game.car.eight_by_eight_variant=0
    game._fit_motor_voice()
    check(audible.stream!=boxer and audible.playing and game.boxer_voice.profile.kind=="diesel","8x8 switches to the diesel loops")
    game.car.eight_by_eight_variant=-1
    game._fit_motor_voice()
    check(audible.stream==boxer and audible.playing,"the boxer returns with the van")
    check(audible.pitch_scale > 4.0 and audible.volume_db > -22.0,"ground motor audible at high RPM before takeoff")
    await press("toggle_flight")
    await ticks(16)
    check(game.flight.active and ride.motor_rpm>3000.0,"flight active with ground solver RPM frozen high")
    check(game.flight_cue.stream==load("res://audio/cyber_start.wav"),"take-off plays the spool-up cue")
    check(audible.volume_db < -48.0,"frozen boxer disappears promptly while airborne")
    var jets: AudioStreamPlayer=game.get_node_or_null("FlightSound")
    check(jets != null and jets.stream != null and jets.playing and jets.volume_db > -30.0,"separate powered-flight loop replaces boxer")
    if jets != null:
        await ticks(150)
        var hover_pitch := jets.pitch_scale
        Input.action_press("flight_up")
        await ticks(245)
        Input.action_release("flight_up")
        check(jets.pitch_scale > hover_pitch + 0.14,"jet pitch responds to climb, not frozen ground RPM")
        await press("flight_cut_engines")
        await ticks(16)
        check(game.flight.engine_cut and jets.volume_db < -55.0 and audible.volume_db < -55.0,"both motor voices silent during unpowered drop")
        for i in 720:
            await ticks(1)
            if game.flight.drop_flare:
                break
        await ticks(15)
        check(game.flight.active and game.flight.drop_flare and jets.volume_db > -29.0 and audible.volume_db < -55.0,"flare relights only jets")
        check(game.flight_cue.stream==load("res://audio/cyber_relight.wav"),"flare plays the relight cue")
    if game.flight.active and (not game.flight.engine_cut and not game.flight.drop_flare):
        await press("toggle_flight")
    for i in 900:
        await ticks(1)
        if not game.flight.active:
            break
    await ticks(18)
    check(not game.flight.active and audible.volume_db > -28.0 and audible.pitch_scale < 3.0,"ground boxer returns at current RPM after touchdown")
    if jets != null:
        check(jets.volume_db < -50.0,"flight loop fades out after touchdown")
    await press("mute_engine")
    check(audible.volume_db <= -74.0 and (jets == null or jets.volume_db <= -74.0),"mute covers both voices")
    game.queue_free()
    await process_frame
    OS.delay_msec(120) # the mixer thread lets go of the loops
    await process_frame
    quit(int(failures!=0))
