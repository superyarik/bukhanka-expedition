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
    var scene = load("res://lab.tscn")
    var lab = scene.instantiate()
    root.add_child(lab)
    current_scene = lab
    var car = lab.car
    voice.advance(1.0, car.idle_rpm, car.max_rpm, 0.0, 0.0, false)
    var idle_level: float = voice.level
    var idle_pitch: float = voice.pitch
    check(absf(idle_pitch - 1.0) < 0.03 and idle_level > 0.0, "idle plays the idle loop at its rendered speed")
    check(voice.gains[5] > 0.95 and voice.gains[0] < 0.1, "idle uses the coasting layer")
    voice.advance(1.0, 3300.0, car.max_rpm, 1.0, 1.0, false)
    check(voice.pitch / idle_pitch > 3.8, "pitch rises with rpm; no early pitch ceiling")
    check(voice.level > idle_level * 1.3 and voice.gains[3] > 0.95 and voice.gains[8] < 0.1, "load is louder and uses the loaded band of this rpm")
    var steady := true
    for rpm in range(800, 5180, 20):
        for load_amount in [0.0, 0.4, 1.0]:
            voice.advance(1.0, rpm, car.max_rpm, load_amount, load_amount, false)
            var power := 0.0
            for gain: float in voice.gains:
                power += gain * gain
            steady = steady and absf(power - 1.0) < 0.02
    check(steady, "bands and load layers crossfade at constant power")
    for i in range(100):
        voice.advance(1.0 / 60.0, car.max_rpm * 1.093, car.max_rpm, 1.0, 0.4, i == 0)
    check(voice.limiter_on and voice.gains[voice.LIMITER] > 0.95 and voice.gains[4] < 0.1, "fuel cut takes over on the limiter")
    # The cut lives in the loop: two cycles fire, two are silent apart from the backfire.
    for kind in ["boxer", "diesel"]:
        var cut: AudioStreamWAV = load("res://audio/%s_limiter.wav" % kind)
        var fire := 0.0
        var gap := 0.0
        for cycle in 80:
            var sum := 0.0
            for i in range(0, 1800, 4):
                sum += absf(float(cut.data.decode_s16((cycle * 3600 + 1800 + i) * 2)))
            if cycle % 4 == 1:
                fire += sum
            elif cycle % 4 == 3:
                gap += sum
        check(gap < fire * 0.6, "%s limiter alternates firing and cut (%.2f)" % [kind, gap / fire])
    voice.advance(0.25, car.max_rpm * 1.09, car.max_rpm, 0.0, 0.0, true)
    check(not voice.limiter_on, "high-RPM coast does not imitate foot-on-throttle limiter")
    voice.advance(0.25, car.max_rpm, car.max_rpm, 1.0, 1.0, false)
    check(not voice.limiter_on, "nominal redline without actual cut does not stutter")
    var pops := 0
    var bangs := 0
    for lift in 40:
        voice.advance(0.3, car.max_rpm * 0.9, car.max_rpm, 1.0, 1.0, false)
        for i in 120:
            voice.advance(1.0 / 60.0, car.max_rpm * 0.7, car.max_rpm, 0.0, 0.0, false)
            pops += int(voice.pop_due != voice.NO_POP)
            bangs += int(voice.pop_due == voice.BANG)
    check(pops > 30 and pops <= 280, "lifting off at high rpm pops now and then (%d in 40 lifts)" % pops)
    check(bangs > 10 and bangs < pops * 0.8, "bangs are mixed with crackle (%d of %d)" % [bangs, pops])
    pops = 0
    for lift in 20:
        voice.advance(0.3, 1800.0, car.max_rpm, 1.0, 1.0, false)
        for i in 60:
            voice.advance(1.0 / 60.0, 1500.0, car.max_rpm, 0.0, 0.0, false)
            pops += int(voice.pop_due != voice.NO_POP)
    check(pops == 0, "gentle driving never pops")
    var share := 0.0
    for i in 20:
        share = voice.crawl(1.0 / 60.0, 0.88, 0.05)
    check(share < 0.45, "8x8 does not jump to top revs from a standstill")
    for i in 120:
        share = voice.crawl(1.0 / 60.0, 0.88, 0.54)
    var before_shift := share
    for i in 40:
        share = voice.crawl(1.0 / 60.0, 0.88, 0.56)
    check(share < before_shift - 0.15, "8x8 revs drop at the range change")
    for i in 120:
        share = voice.crawl(1.0 / 60.0, 0.88, 1.0)
    check(share > 0.85, "8x8 winds up again towards top speed")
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
    var intact := true
    for kind in ["boxer", "diesel"]:
        for i in voice.LAYERS:
            var file: String = "limiter" if i == voice.LIMITER else "%s_%d" % ["load" if i < 5 else "coast", i % 5]
            var wave: AudioStreamWAV = load("res://audio/%s_%s.wav" % [kind, file])
            var cycles := 80 if i == voice.LIMITER else 40
            intact = intact and wave.format == AudioStreamWAV.FORMAT_16_BITS and wave.data.size() >= cycles * 3600 * 2
    check(intact, "all loops stay uncompressed and hold whole engine cycles")
    lab.queue_free()
    await process_frame
    OS.delay_msec(120) # the mixer thread lets go of the loops
    await process_frame
    quit(1 if failures else 0)
