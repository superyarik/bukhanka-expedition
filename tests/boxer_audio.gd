extends SceneTree

var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    if ok:
        print("PASS ", label)
    else:
        failures += 1
        printerr("FAIL ", label)

func _run() -> void:
    var model = load("res://boxer_audio.gd") if ResourceLoader.exists("res://boxer_audio.gd") else null
    if model == null:
        check(false, "boxer sound control exists")
        quit(1)
        return
    var voice = model.new()
    var engine = AudioStreamPlayer.new()
    var edge = AudioStreamPlayer.new()
    root.add_child(engine)
    root.add_child(edge)
    var scene = load("res://lab.tscn")
    var lab = scene.instantiate()
    root.add_child(lab)
    current_scene = lab
    var car = lab.car
    voice.advance(1.0, car.idle_rpm, car.max_rpm, 0.0, 0.0, false)
    var idle_gain: float = voice.body_gain
    var idle_pitch: float = voice.pitch
    var idle_edge: float = voice.edge_gain
    check(idle_pitch > 0.75 and idle_pitch < 1.0 and idle_gain > 0.0, "boxer base rate for actual idle")
    voice.advance(1.0, 3300.0, car.max_rpm, 1.0, 1.0, false)
    check(voice.pitch / idle_pitch > 3.8, "pitch rises with rpm; no early pitch ceiling")
    check(voice.body_gain > idle_gain and voice.edge_gain > idle_edge * 10.0, "load increases exhaust and texture")
    var min_gain := 1.0
    var max_gain := 0.0
    for i in range(100):
        voice.advance(1.0 / 60.0, car.max_rpm * 1.093, car.max_rpm, 1.0, 0.4, i == 0)
        min_gain = minf(min_gain, voice.body_gain)
        max_gain = maxf(max_gain, voice.body_gain)
    check(voice.limiter_on and min_gain < max_gain * 0.4, "high RPM gives alternating audible cuts")
    voice.advance(0.25, car.max_rpm * 1.09, car.max_rpm, 0.0, 0.0, true)
    check(not voice.limiter_on, "high-RPM coast does not imitate foot-on-throttle limiter")
    voice.advance(0.25, car.max_rpm, car.max_rpm, 1.0, 1.0, false)
    check(not voice.limiter_on, "nominal redline without actual cut does not stutter")
    # Real free-rev in neutral: plugin must actually cross its limiter.
    car.current_gear = 0
    car.requested_gear = 0
    var reached := false
    for i in range(220):
        car.throttle_input = 1.0
        car.process_throttle(1.0 / 60.0)
        car.process_motor(1.0 / 60.0)
        voice.advance(1.0 / 60.0, car.motor_rpm, car.max_rpm, car.throttle_input, car.throttle_amount, car.motor_is_redline)
        reached = reached or (car.motor_is_redline and voice.limiter_on)
    check(reached, "GEVP reaches limiter during real free-rev and voice responds")
    check(load("res://audio/boxer_exhaust.wav") is AudioStreamWAV and load("res://audio/boxer_edge.wav") is AudioStreamWAV, "original samples build as Godot WAV resources")
    quit(1 if failures else 0)
