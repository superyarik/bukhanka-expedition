extends Node
## Which graphics are in force, and the way to others in the running game. lab.gd puts it into the game before
## anything is built; what is built afterwards asks `profile`. A new profile is not a new start: every part has a
## step that changes only what differs, one step to a frame, and the trees and the grass take many. Nothing here
## runs in _process, and nothing of the ride is touched.
## For the menu: `request` asks, `settled` tells that the last request is in place, `choice` is what the player
## has chosen and `profile.id` what is in force.
## Once for the last of quick requests, always after `request` has returned: ask first or connect first, both are safe.
## With an error the graphics before it are back.
signal settled(choice: StringName, error: Error)
signal started # `busy` is true from now on, until `settled`

const Settings = preload("res://graphics_settings.gd")
const GraphicsProfile = preload("res://graphics_profile.gd")
const GraphicsLighting = preload("res://graphics_lighting.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const GroundVisuals = preload("res://ground_visuals.gd")
const Forest = preload("res://forest_visuals.gd")
const Fords = preload("res://ford_visuals.gd")
const AtmosphereFx = preload("res://atmosphere_fx.gd")
const VehicleFx = preload("res://vehicle_fx.gd")
const LampHalos = preload("res://lamp_halos.gd")
const LightBeams = preload("res://light_beams.gd")
const Rehearsal = preload("res://graphics_rehearsal.gd")
const WebShaders = preload("res://web_shaders.gd")
const SLICE := 4000 # microseconds of a frame that the long steps may take

var settings: Settings
var choice := &"auto"   # of the player or of the command line: one of Settings.CHOICES
var profile: Dictionary # in force, of graphics_profile.gd
var busy := false
var slow := false # graphics_guard.gd has measured this computer: for the rest of the run «Авто» is «Экономный»
## Each takes the new profile and the former one, and returns an Error. To take it back it is called the other way round.
var steps: Array[Callable] = [_shaders,_props,_ground,_van,_water,_air,_halos,_beams,_dust,_grass,_trees]
var _game: Node3D # lab.gd
var _env: Environment
var _sun: DirectionalLight3D
var _next := &""  # the last request, "" when it is being served
var _keep := true # and whether it is the player's own
var _slice := 0   # when this frame began to work, in microseconds
var _told := false
var _made: Array[Resource] = [] # the shaders of the profiles seen so far: one that nobody holds is made again

func begin(path: String) -> void:
    settings = Settings.new(path)
    choice = first_choice(OS.get_cmdline_user_args(),settings.load_choice())
    profile = resolve(choice)
    WebShaders.remember(profile.id)
    WebShaders.choose(profile.id)
    MobileQuality.stays = MobileQuality.wanted()
    MobileQuality.light = profile.id == &"mobile" or MobileQuality.stays

## The command line is stronger than the file, and nothing of it is ever written. --mobile-quality is the
## preview of a phone, and the way to start when a saved choice will not.
static func first_choice(args: PackedStringArray, saved: StringName) -> StringName:
    if "--mobile-quality" in args:
        return &"mobile"
    for arg in args:
        if arg.begins_with("--gfx-profile=") and StringName(arg.trim_prefix("--gfx-profile=")) in Settings.CHOICES:
            return StringName(arg.trim_prefix("--gfx-profile="))
    return saved

## What a choice means on this device.
static func resolve(asked: StringName) -> Dictionary:
    return GraphicsProfile.resolve(asked,MobileQuality.wanted(),OS.has_feature("web"))

## What it means in this run.
func meant(asked: StringName) -> Dictionary:
    return resolve(&"mobile" if slow and asked == &"auto" else asked)

## Whether a part of it comes only with the next start: a phone keeps the number of maps of the sun's shadow, one for
## «Экономный» and two for the others. See fit_device of mobile_quality.gd.
func waits(asked: StringName) -> bool:
    return MobileQuality.wanted() and (meant(asked).id == &"mobile") != (_sun.directional_shadow_mode == DirectionalLight3D.SHADOW_ORTHOGONAL)

## The files of a profile that are not in the memory of every game.
static func files(wanted: Dictionary) -> PackedStringArray:
    var list := GroundVisuals.files(wanted)+Forest.files(wanted)+Fords.files(wanted)
    if wanted.haze == GraphicsProfile.HAZE_LAYERS and not GraphicsProfile.disabled("haze"):
        list.append(AtmosphereFx.LAYER)
    if LightBeams.wanted(wanted):
        list.append(LightBeams.SHADER)
    list.append(VehicleFx.PUFF)
    return list

## The rest of the start, when the game is built and before its first picture.
func start(game: Node3D, env: Environment, sun: DirectionalLight3D) -> void:
    _game = game
    _env = env
    _sun = sun
    if MobileQuality.wanted():
        MobileQuality.fit_device(game)
    for file in files(profile):
        if file.ends_with(".gdshader"):
            _made.append(load(file))
    for step: Callable in [_props,_ground,_air,_halos,_beams]: # the others were built for this profile
        step.call(profile,{})

## The last of quick requests wins. A name that is not one of Settings.CHOICES asks for nothing. Without `keep` it is
## for this run only: `choice` and the file stay what the player has chosen, and it never pushes out a request of the
## player that still waits.
func request(wanted: StringName, keep := true) -> void:
    if wanted not in Settings.CHOICES or (not keep and _keep and _next != &""):
        return
    _next = wanted
    _keep = keep
    if busy:
        return
    busy = true
    started.emit()
    var chosen := false
    while true:
        await _frame()
        var asked := _next
        var kept := _keep
        _next = &""
        var error := await _change(meant(asked))
        if error != OK: # said here, because `settled` tells of the last request only
            push_warning("Graphics «%s» failed, the former ones stay: %s" % [asked,error_string(error)])
        if error == OK and kept:
            choice = asked
            chosen = true
        if _next == &"":
            if chosen: # also by an earlier request, when the last one has failed
                _save()
            busy = false
            settled.emit(asked,error)
            return

func _save() -> void:
    if settings.save_choice(choice) == OK:
        WebShaders.remember(resolve(choice).id) # of the next start: not meant(), `slow` ends with this run
    elif not _told:
        _told = true
        _game._notify("Выбор графики не сохранён: он действует до выхода")

func _change(to: Dictionary) -> Error:
    var from := profile
    if to == from:
        return OK
    var held: Array[Resource] = []
    for file in files(to):
        var found := await _load(file)
        if found == null:
            return ERR_FILE_CANT_OPEN # and nothing has been touched
        held.append(found)
        if found is Shader and found not in _made:
            _made.append(found)
    for i in steps.size():
        await _frame()
        var error: Error = await steps[i].call(to,from)
        if error != OK:
            for k in range(i,-1,-1):
                await steps[k].call(from,to)
            return error
    profile = to
    return OK

## In the background where there are threads: a browser has none, and all of it in its memory.
func _load(file: String) -> Resource:
    if ResourceLoader.has_cached(file) or OS.has_feature("web"):
        return load(file)
    if not ResourceLoader.exists(file) or ResourceLoader.load_threaded_request(file) != OK:
        return null
    while ResourceLoader.load_threaded_get_status(file) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
        await _frame()
    return ResourceLoader.load_threaded_get(file)

func _frame() -> void:
    await get_tree().process_frame
    _slice = Time.get_ticks_usec()

## For a long step, between two pieces of its work.
func _pause() -> void:
    if Time.get_ticks_usec()-_slice > SLICE:
        await _frame()

# ---------------------------------------------------------------------------- the steps

## Between «Экономный» and the others, on a PC. On a phone none of this changes: see fit_device and "in_post". Smooth
## edges alone are no reason: «Сбалансированный» -> «Высокий» has a longest frame under 30 ms without this, of 165 ms with it.
func _shaders(to: Dictionary, from: Dictionary) -> Error:
    if not MobileQuality.wanted():
        WebShaders.choose(to.id)
    if (to.id == &"mobile") != (from.id == &"mobile") and not MobileQuality.wanted():
        await WebShaders.ready(get_tree())
        await Rehearsal.run(get_viewport().get_camera_3d(),MobileQuality.shader_settings(_game,to.id == &"mobile"),to.scale_3d,_msaa(to))
    return OK

## Props, lamps and shadows of «Экономный», or all of them back. The 3D scale, "in_post" and the edges change in one
## frame: a picture between them would make all shaders anew.
func _props(to: Dictionary, _from: Dictionary) -> Error:
    if MobileQuality.wanted():
        MobileQuality.fit_picture(_game,to.scale_3d,to.shadow_m) # all else of it stays, see fit_device
    elif to.id == &"mobile":
        MobileQuality.apply(_game)
    else:
        MobileQuality.restore()
    GraphicsLighting.new().apply(_env,_sun,to)
    _edges(to)
    return OK

func _edges(to: Dictionary) -> void:
    get_viewport().msaa_3d = _msaa(to)

func _msaa(to: Dictionary) -> Viewport.MSAA:
    return Viewport.MSAA_DISABLED if GraphicsProfile.disabled("msaa") else to.msaa

func _ground(to: Dictionary, _from: Dictionary) -> Error:
    if not GraphicsProfile.disabled("ground"):
        _game.course.dress_ground(_game.ground_visuals.material_for(to))
        _game.ground_visuals.keep_only(to)
    return OK

func _van(to: Dictionary, from: Dictionary) -> Error:
    if to.van_shade != from.van_shade and is_instance_valid(_game.body_art):
        for body: Node3D in [_game.body_art]+_game.big_body_art+_game.mountain_fleet.parked:
            GraphicsLighting.shade_van(body,to.van_shade and not GraphicsProfile.disabled("van_shade"))
    return OK

func _water(to: Dictionary, from: Dictionary) -> Error:
    _game.course.profile = to
    var fords: Fords = _game.course.fords
    if fords == null or to.water_detail == from.water_detail:
        return OK
    for id: StringName in Fords.FORDS:
        fords.bind_ford(id,fords.mesh_of(id),fords.length_of(id),to)
    return OK

func _air(to: Dictionary, from: Dictionary) -> Error:
    if _game.atmosphere != null and to.haze != from.get("haze",-1):
        _game.atmosphere.apply_profile(to,_game.car,_game.trailer_rig)
    return OK

func _halos(to: Dictionary, _from: Dictionary) -> Error:
    var glow: bool = to.glow and not GraphicsProfile.disabled("glow")
    if glow and _game.halos == null:
        _game.halos = LampHalos.new()
        _game.halos.name = "LampHalos"
        _game.add_child(_game.halos)
        _game.halos.setup(_game.lamps,_game.body_art,_game.big_body_art,_game.trailer_rig.trailer_lamps)
    elif not glow and _game.halos != null:
        _game.halos.clear()
        _game.halos.free()
        _game.halos = null
    return OK

func _beams(to: Dictionary, _from: Dictionary) -> Error:
    if LightBeams.wanted(to) and _game.light_beams == null:
        _game.light_beams = LightBeams.new()
        _game.light_beams.name = "LightBeams"
        _game.light_beams.setup(_game.lamps,_game.car,_game.trailer_rig,_env)
    elif not LightBeams.wanted(to) and _game.light_beams != null:
        _game.light_beams.free()
        _game.light_beams = null
    return OK

func _dust(to: Dictionary, from: Dictionary) -> Error:
    if ["dust_cap","dust_life","exhaust_cap","puff_wide"].any(func(key: String) -> bool: return to[key] != from[key]):
        _game.vehicle_fx.set_profile(to)
    return OK

func _grass(to: Dictionary, _from: Dictionary) -> Error:
    var undergrowth: Node3D = _game.course.get_node_or_null("Undergrowth")
    if undergrowth != null:
        await undergrowth.apply_profile(to,_pause)
    return OK

func _trees(to: Dictionary, _from: Dictionary) -> Error:
    await _game.course.get_node("Forest").apply_profile(to,_pause)
    return OK
