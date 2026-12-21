extends SceneTree

var failures := 0
var lab: Node3D

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func roll(x: float, z: float, heading: float, speed: float) -> void:
    lab._teleport(Vector3(x,lab.course.sample(x,z)+0.64,z),heading)
    await ticks(120)
    lab.car.linear_velocity = -lab.car.global_basis.z * speed
    for i in 12:
        lab._update_audio(1.0/30.0)
    print("ROAD sample ",x,",",z," speed=",lab.car.linear_velocity.length()," contacts=",lab.car.get_wheel_contact_count()," db=",lab.road_sound.volume_db," pitch=",lab.road_sound.pitch_scale)

func _run() -> void:
    lab=load("res://lab.tscn").instantiate()
    root.add_child(lab)
    current_scene=lab
    lab._make_audio()
    var sound: AudioStreamPlayer=lab.road_sound
    check(sound.stream.get_length() >= 12.0, "texture does not noticeably recur every second")
    check(sound.stream.format == AudioStreamWAV.FORMAT_16_BITS, "the loop stays uncompressed through import")
    check(sound.volume_db <= -74.0, "road audio starts silent at rest")
    await roll(-367.0,-91.0,PI/2.0,16.0)
    check(lab.car.get_wheel_contact_count() == 4 and lab.car.linear_velocity.length()>15.0,"paved comparison has four contacts and real speed")
    check(sound.volume_db < -65.0,"fast rolling on asphalt has no gravel hiss")
    check(is_equal_approx(sound.pitch_scale,1.0),"road pitch does not climb with speed")
    await roll(228.0,-199.0,0.0,11.0)
    check(lab.car.get_wheel_contact_count() >= 3, "rough surface comparison has live contacts")
    check(sound.volume_db > -58.0 and sound.volume_db < -28.0,"wet clay keeps only a quiet rolling texture")
    check(is_equal_approx(sound.pitch_scale,1.0),"rough-terrain playback also stays at a fixed pitch")
    lab.car.linear_velocity=Vector3(0,12,0)
    for i in 20:
        lab._update_audio(0.05)
    check(sound.volume_db <= -70.0,"vertical speed alone does not generate road noise")
    lab.car.linear_velocity=Vector3(0,0,13)
    for i in 12:
        lab._update_audio(1.0/30.0)
    check(sound.volume_db > -58.0,"road layer audible before mute")
    lab.audio_on=false
    lab._update_audio(0.016)
    check(sound.volume_db <= -74.0,"mute immediately silences the road layer")
    lab.queue_free()
    await process_frame
    quit(int(failures>0))
