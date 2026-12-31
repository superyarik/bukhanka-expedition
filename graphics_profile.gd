extends RefCounted
## What each graphics profile asks for. Pure data: lab.gd picks the profile and hands it to those that act
## on it: the lighting, the ground materials, the lamp halos, the van shade and the forest of the course.
const MobileQuality = preload("res://mobile_quality.gd")

# Starting values of the PC, to be tuned by eye and by measurement.
const SSAO_RADIUS := 0.8
const SSAO_INTENSITY := 1.0
const BALANCED_SHADOW_M := 55.0
const ULTRA_SHADOW_M := 90.0
# Side of the squares that the trees are batched in (forest_visuals.gd), chosen by counting draw calls on
# the views of tools/perf: 96 m adds at most 8 to 0.41.0 on a phone and on a PC, and still cuts triangles.
# 72 m added 12 on a phone and 24 on a PC, 36 m 73 on a PC.
const FOREST_SECTOR_M := 96.0
# From the camera to the foot of a tree: here the near level hands it over to the far one.
const FOREST_NEAR_M := 45.0
const FOREST_NEAR_PC_M := 80.0
# Side of the squares of the near trees, drawn only within reach of the hand-over. A phone: 48 m adds at
# most 4 draw calls to 0.41.0, 32 m added 7 and saved no triangles. A PC sees most of its trees near:
# 96 m adds 5, 48 m added 19 (winter night).
const FOREST_CELL_M := 48.0
const FOREST_CELL_PC_M := 96.0

## `--gfx-profile=mobile` on a PC is not the preview of a phone: the phone's settings come with --mobile-quality.
static func resolve(requested: StringName, handheld: bool, web: bool) -> Dictionary:
    var id := requested
    if id not in [&"mobile",&"balanced",&"ultra"]:
        id = &"mobile" if handheld else &"balanced"
    if id == &"mobile":
        # No baked van shade on a phone: on a hot Galaxy M12 it cost 0.8-2.35 ms (views C, E, G, G_hall).
        return {"id":id,"ssao":false,"glow":false,"van_shade":false,"ground_detail":false,
            "shadow_m":MobileQuality.SUN_SHADOW_DISTANCE,"scale_3d":MobileQuality.SCALE_3D,
            "forest_sector_m":FOREST_SECTOR_M,"forest_cell_m":FOREST_CELL_M,"lod_near_m":FOREST_NEAR_M}
    # "glow" is the halo of the lamps (lamp_halos.gd), not the engine's glow, which stays off.
    # SSAO is off everywhere: on snow it drew a grey fringe round fence posts and rails, and on the van
    # the baked shade does the visible work. --gfx-disable=ao and the constants wait for another try.
    # The halos stay off in a browser: nobody has measured them there, and speed must not suffer.
    # "ground_detail" is the full ground shader; nobody has measured it in a browser.
    # Its two 1024 maps are not in the Android and web packages (exclude_filter of Android, Web, Web Offline).
    # The trees of a browser are handed over as on a phone, for the same reason.
    return {"id":id,"ssao":false,"glow":not web,"van_shade":true,"ground_detail":not web,
        "shadow_m":ULTRA_SHADOW_M if id == &"ultra" else BALANCED_SHADOW_M,"scale_3d":1.0,
        "forest_sector_m":FOREST_SECTOR_M,"forest_cell_m":FOREST_CELL_M if web else FOREST_CELL_PC_M,
        "lod_near_m":FOREST_NEAR_M if web else FOREST_NEAR_PC_M}

## A group of new effects switched off by --gfx-disable=ao,glow. Read from the command line only.
static func disabled(group: String) -> bool:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--gfx-disable=") and group in arg.trim_prefix("--gfx-disable=").split(","):
            return true
    return false
