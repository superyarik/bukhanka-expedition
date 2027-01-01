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
# From the camera to the foot of a tree: here one level hands it over to the next (forest_visuals.gd).
# A phone has two levels, a PC two of cards before the same two.
const FOREST_NEAR_M := 45.0
const FOREST_NEAR_PC_M := 30.0
const FOREST_MID_PC_M := 80.0
const FOREST_FAR_PC_M := 150.0
# Side of the squares of the level next to the camera, drawn only within reach; the other levels are in
# FOREST_SECTOR_M. A phone: 48 m adds at most 4 draw calls to 0.41.0, 32 m added 7 and saved no triangles.
# A PC: 24 m adds at most 16 and 20 % of the triangles (view J at night), 96 m added 18 and 59 %; finer
# squares for the other levels save little and cost calls.
const FOREST_CELL_M := 48.0
const FOREST_CELL_PC_M := 24.0
# Grass and ferns (undergrowth.gd): the share of the plants, and metres from the camera to the last of them.
const GRASS_RATIO := 0.25
const GRASS_RATIO_BALANCED := 0.6
const GRASS_TO_M := 25.0
const GRASS_TO_BALANCED_M := 45.0
const GRASS_TO_ULTRA_M := 60.0
# A PC that needs more for one frame in twenty gets «Экономный» from «Авто» (graphics_guard.gd).
const SLOW_MS := 22.0
# Low haze (atmosphere_fx.gd): none, the engine's height fog, or that and soft layers over the water.
enum {HAZE_NONE,HAZE_FOG,HAZE_LAYERS}

## The one place where the device limits a choice. `handheld`: a phone, a tablet or a touch browser. A name that is
## not known is Auto.
## A phone that asks for more than «mobile» gets more of the same: the whole resolution, a longer shadow, more grass
## and more dust. Nothing that needs another shader: one new lit shader holds the picture of a weak phone for more
## than two seconds. The trees and the ground of a PC are not even in the Android and web packages (exclude_filter of
## Android, Web, Web Offline).
static func resolve(requested: StringName, handheld: bool, web: bool) -> Dictionary:
    var id := requested
    if id not in [&"mobile",&"balanced",&"ultra"]:
        id = &"mobile" if handheld else &"balanced"
    var shadow_m := ULTRA_SHADOW_M if id == &"ultra" else BALANCED_SHADOW_M
    if id == &"mobile" or handheld:
        # No baked van shade on a phone: on a hot Galaxy M12 it cost 0.8-2.35 ms (views C, E, G, G_hall).
        var light := {"id":id,"ssao":false,"glow":false,"beams":false,"van_shade":false,"ground_detail":false,"water_detail":false,
            "haze":HAZE_FOG,"shadow_m":MobileQuality.SUN_SHADOW_DISTANCE,"scale_3d":MobileQuality.SCALE_3D,"in_post":false,"msaa":Viewport.MSAA_DISABLED}.merged(_forest(false)).merged(_grass(id,web)).merged(_puffs(id != &"mobile" and not web))
        if id != &"mobile":
            light.merge({"shadow_m":shadow_m,"scale_3d":1.0,"in_post":true},true)
        return light
    # "glow" is the halo of the lamps (lamp_halos.gd), not the engine's glow, which stays off.
    # SSAO is off everywhere: on snow it drew a grey fringe round fence posts and rails, and on the van
    # the baked shade does the visible work. --gfx-disable=ao and the constants wait for another try.
    # The halos stay off in a browser: nobody has measured them there, and speed must not suffer. So do the beams
    # of the lamps in the air (light_beams.gd).
    # "ground_detail" is the full ground shader; nobody has measured it in a browser.
    # A browser has the trees, the water and the haze of a phone, for the same reasons.
    # "msaa" smooths the edges of the geometry: the van, the rails, the far trees. It does nothing for the leaves and
    # needles of the cards near the camera: their edges come from the alpha of a picture, and GL Compatibility of 4.8 has
    # no alpha to coverage, nor FXAA, SMAA or TAA. Twice was too little to see on a PC that has to pay for it with every
    # frame, so «Сбалансированный» goes without; nobody has measured it in a browser.
    return {"id":id,"msaa":Viewport.MSAA_4X if id == &"ultra" and not web else Viewport.MSAA_DISABLED,"ssao":false,"glow":not web,"beams":not web,"van_shade":true,"ground_detail":not web,"water_detail":not web,
        "haze":HAZE_FOG if web else HAZE_LAYERS,"shadow_m":shadow_m,"scale_3d":1.0,"in_post":false}.merged(_forest(not web)).merged(_grass(id,web)).merged(_puffs(not web))

## What «Авто» should be on a PC whose frames take `p95_ms`, when it is `current` now: one step down, never up.
## «Высокий» is never Auto's own.
static func guard(p95_ms: float, current: StringName) -> StringName:
    return &"mobile" if current == &"balanced" and p95_ms > SLOW_MS else current

## "forest_detail" is the trees of cards near the camera. Their meshes and atlas are not in the Android and
## web packages either: without it only the two opaque levels are there, handed over at "lod_near_m".
static func _forest(detail: bool) -> Dictionary:
    if not detail:
        return {"forest_detail":false,"forest_sector_m":FOREST_SECTOR_M,"forest_cell_m":FOREST_CELL_M,"lod_near_m":FOREST_NEAR_M}
    return {"forest_detail":true,"forest_sector_m":FOREST_SECTOR_M,"forest_cell_m":FOREST_CELL_PC_M,
        "lod_near_m":FOREST_NEAR_PC_M,"lod_mid_m":FOREST_MID_PC_M,"lod_far_m":FOREST_FAR_PC_M}

static func _grass(id: StringName, web: bool) -> Dictionary:
    if id == &"mobile" or web:
        return {"grass_ratio":GRASS_RATIO,"grass_to_m":GRASS_TO_M}
    if id == &"balanced":
        return {"grass_ratio":GRASS_RATIO_BALANCED,"grass_to_m":GRASS_TO_BALANCED_M}
    return {"grass_ratio":1.0,"grass_to_m":GRASS_TO_ULTRA_M}

## Puffs of the dust and of the exhaust that live at once (vehicle_fx.gd), for the whole van with all its wheels,
## and how wide one may look: its radius as a share of its distance. A phone pays for the covered picture.
static func _puffs(full: bool) -> Dictionary:
    return {"dust_cap":96,"dust_life":1.6,"exhaust_cap":24,"puff_wide":0.32} if full else {"dust_cap":24,"dust_life":1.2,"exhaust_cap":12,"puff_wide":0.2}

## A group of new effects switched off by --gfx-disable=ao,glow. Read from the command line only.
static func disabled(group: String) -> bool:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--gfx-disable=") and group in arg.trim_prefix("--gfx-disable=").split(","):
            return true
    return false
