extends SceneTree
## Phones show the installed build in the corner; desktop does not. Run plain and with -- --touch.
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func _run() -> void:
    var game: Node3D = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    await process_frame
    var label := game.find_child("VersionLabel",true,false) as Label
    var build := str(ProjectSettings.get_setting("application/config/version"))
    if game.touch_ui:
        check(label != null and label.text == "Игра " + build,"phone shows the build version: " + (label.text if label else "none"))
    else:
        check(label == null,"desktop has no version label")
    quit(1 if failures else 0)
