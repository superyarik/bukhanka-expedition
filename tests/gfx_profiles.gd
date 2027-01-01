extends SceneTree
## The choice of the graphics: what each device gets for it, and the file that keeps it.
const GraphicsProfile = preload("res://graphics_profile.gd")
const Settings = preload("res://graphics_settings.gd")
const TEST_FILE := "user://graphics-test.cfg" # of every game that a test starts
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func write(path: String, text: String) -> void:
    var file := FileAccess.open(path,FileAccess.WRITE)
    file.store_string(text)
    file.close()

func bytes(path: String) -> PackedByteArray:
    return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()

## name -> [handheld, web]
const DEVICES := {"a phone":[true,false],"a touch browser":[true,true],"a PC":[false,false],"a desktop browser":[false,true]}

func resolve_matrix() -> void:
    for device: String in DEVICES:
        var handheld: bool = DEVICES[device][0]
        var web: bool = DEVICES[device][1]
        var got := {}
        for choice in Settings.CHOICES:
            got[choice] = GraphicsProfile.resolve(choice,handheld,web)
        check(got[&"auto"].id==(&"mobile" if handheld else &"balanced"),"resolve_matrix: Auto on %s is %s" % [device,got[&"auto"].id])
        check([&"mobile",&"balanced",&"ultra"].all(func(id: StringName) -> bool: return got[id].id==id),"resolve_matrix: %s takes each of the three when asked for it" % device)
        check(got[&"mobile"]==GraphicsProfile.resolve(&"mobile",true,false),"resolve_matrix: «mobile» is the same on %s as on a phone" % device)
        for id: StringName in [&"balanced",&"ultra"]:
            var has: Dictionary = got[id]
            var pc := device=="a PC"
            check([has.forest_detail,has.ground_detail,has.glow,has.beams,has.haze==GraphicsProfile.HAZE_LAYERS]==[pc,pc,pc,pc,pc],"resolve_matrix: trees of cards, the full ground, halos, beams and haze in layers for %s on a PC only, not on %s" % [id,device])
            check(has.water_detail==not web and has.van_shade==not handheld,"resolve_matrix: %s on %s: full water %s, van shade %s" % [id,device,has.water_detail,has.van_shade])
            check(is_equal_approx(has.scale_3d,1.0) and has.shadow_m==(55.0 if id==&"balanced" else 90.0),"resolve_matrix: %s on %s: full resolution, the sun's shadow to %.0f m" % [id,device,has.shadow_m])
            var grass := [0.25,25.0] if web else [0.6,45.0] if id==&"balanced" else [1.0,60.0]
            check([has.grass_ratio,has.grass_to_m]==grass and has.dust_cap==(24 if web else 96),"resolve_matrix: %s on %s: grass %s, %d puffs of dust" % [id,device,[has.grass_ratio,has.grass_to_m],has.dust_cap])

func file_of(text: String) -> Settings:
    var settings := Settings.new(TEST_FILE)
    write(TEST_FILE,text)
    return settings

func roundtrip_settings() -> void:
    var settings := Settings.new(TEST_FILE)
    DirAccess.remove_absolute(TEST_FILE)
    check(settings.load_choice()==&"auto" and not FileAccess.file_exists(TEST_FILE),"roundtrip_settings: no file is Auto, and reading makes none")
    for choice in Settings.CHOICES:
        check(settings.save_choice(choice)==OK and Settings.new(TEST_FILE).load_choice()==choice,"roundtrip_settings: %s comes back" % choice)
    var cfg := ConfigFile.new()
    cfg.load(TEST_FILE)
    check(cfg.get_sections()==PackedStringArray(["graphics"]) and cfg.get_value("graphics","schema")==1 and cfg.get_value("graphics","profile")=="ultra","roundtrip_settings: the file says schema 1 and the profile")
    for bad: Array in [["broken","[graphics\nprofile==ultra\n\"\"\""],["binary","\u0001\u0002[["],["empty",""],["an unknown value","[graphics]\nschema=1\nprofile=\"best\"\n"],["a number","[graphics]\nschema=1\nprofile=3\n"],
        ["a newer schema","[graphics]\nschema=2\nprofile=\"ultra\"\n"],["no schema","[graphics]\nprofile=\"ultra\"\n"],["a schema of words","[graphics]\nschema=\"one\"\nprofile=\"ultra\"\n"]]:
        settings = file_of(bad[1])
        var before := bytes(TEST_FILE)
        Engine.print_error_messages = false # the engine tells of the broken one
        var got := settings.load_choice()
        Engine.print_error_messages = true
        check(got==&"auto" and bytes(TEST_FILE)==before,"roundtrip_settings: %s is Auto and the file is left alone" % bad[0])
        check(settings.save_choice(&"mobile")==OK and settings.load_choice()==&"mobile","roundtrip_settings: %s is mended by the next save" % bad[0])
    DirAccess.remove_absolute(TEST_FILE)

func _run() -> void:
    resolve_matrix()
    roundtrip_settings()
    print("GFX_PROFILES failures=",failures)
    quit(1 if failures else 0)
