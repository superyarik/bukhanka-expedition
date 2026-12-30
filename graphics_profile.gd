extends RefCounted
## What each graphics profile asks for. Pure data: who asks for which profile is lab.gd's business.
## Only graphics_lighting.gd and the phone settings act on it.
const MobileQuality = preload("res://mobile_quality.gd")

# Starting values of the PC, to be tuned by eye and by measurement.
const SSAO_RADIUS := 0.8
const SSAO_INTENSITY := 1.0
const BALANCED_SHADOW_M := 55.0
const ULTRA_SHADOW_M := 90.0

## `--gfx-profile=mobile` on a PC is not the preview of a phone: the phone's settings come with --mobile-quality.
static func resolve(requested: StringName, handheld: bool, web: bool) -> Dictionary:
    var id := requested
    if id not in [&"mobile",&"balanced",&"ultra"]:
        id = &"mobile" if handheld else &"balanced"
    if id == &"mobile":
        # No baked van shade on a phone: on a hot Galaxy M12 it cost 0.8-2.35 ms (views C, E, G, G_hall).
        return {"id":id,"ssao":false,"glow":false,"van_shade":false,"ground_detail":false,
            "shadow_m":MobileQuality.SUN_SHADOW_DISTANCE,"scale_3d":MobileQuality.SCALE_3D}
    # "glow" is the halo of the lamps (lamp_halos.gd), not the engine's glow, which stays off.
    # SSAO is off everywhere: on snow it drew a grey fringe round fence posts and rails, and on the van
    # the baked shade does the visible work. --gfx-disable=ao and the constants wait for another try.
    # The halos stay off in a browser: nobody has measured them there, and speed must not suffer.
    # "ground_detail" is the full ground shader; nobody has measured it in a browser.
    # Its two 1024 maps are not in the Android and web packages (exclude_filter of Android, Web, Web Offline).
    return {"id":id,"ssao":false,"glow":not web,"van_shade":true,"ground_detail":not web,
        "shadow_m":ULTRA_SHADOW_M if id == &"ultra" else BALANCED_SHADOW_M,"scale_3d":1.0}

## A group of new effects switched off by --gfx-disable=ao,glow. Read from the command line only.
static func disabled(group: String) -> bool:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--gfx-disable=") and group in arg.trim_prefix("--gfx-disable=").split(","):
            return true
    return false
