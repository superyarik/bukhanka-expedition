extends SceneTree
## PC entry of the graphics stand:
## godot --path . --resolution 1600x900 --script res://tools/perf/graphics_route.gd -- --gfx-mode=capture --gfx-out=<dir>
## Options: --gfx-mode=capture|quick|full|still|cold, --gfx-view=<id,id>|all, --gfx-out=, --gfx-sha=,
## --gfx-disable=, --gfx-profile=. Add --mobile-quality for the phone settings.

func _initialize() -> void:
    var options := {}
    for arg in OS.get_cmdline_user_args():
        if not arg.begins_with("--gfx-"):
            continue
        var pair := arg.trim_prefix("--gfx-").split("=",true,1)
        var key := "views" if pair[0]=="view" else pair[0]
        options[key] = pair[1] if pair.size()>1 else ""
    var stand: Node = load("res://tools/perf/graphics_stand.gd").new()
    root.add_child(stand)
    stand.run.call_deferred(options)
