extends Node3D
const TrailerRig = preload("res://trailer_rig.gd")
const Course = preload("res://expedition_terrain.gd")
const Run = preload("res://route_run.gd")
const RouteMap = preload("res://route_map.gd")
const FreeMap = preload("res://free_map.gd")
const MudSpray = preload("res://mud_spray.gd")
const WetSpray = preload("res://wheel_wet_spray.gd")
const CyberFlight = preload("res://cyber_flight.gd")
const TiltControl = preload("res://tilt_control.gd")
const DriftSmoke = preload("res://drift_smoke.gd")
const VehicleFx = preload("res://vehicle_fx.gd")
const DriftKit = preload("res://drift_kit.gd")
const GarageFleet = preload("res://garage_fleet.gd")
const MountainFleet = preload("res://mountain_fleet.gd")
const BoxerAudio = preload("res://boxer_audio.gd")
const EightArt = preload("res://eight_by_eight_art.gd")
const DayNight = preload("res://day_night.gd")
const VehicleLamps = preload("res://vehicle_lamps.gd")
const WinterWeather = preload("res://winter_weather.gd")
const GrassTracks = preload("res://grass_tracks.gd")
const CabinPlush = preload("res://cabin_plush.gd")
const VanGrime = preload("res://van_grime.gd")
const AxleArt = preload("res://axle_art.gd")
const TempleLayout = preload("res://lost_temple_layout.gd")
const SummitLayout = preload("res://summit_layout.gd")
const SharkTaxi = preload("res://shark_taxi.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const GraphicsProfile = preload("res://graphics_profile.gd")
const GraphicsSettings = preload("res://graphics_settings.gd")
const GraphicsSwitch = preload("res://graphics_switch.gd")
const GraphicsMenu = preload("res://graphics_menu.gd")
const GraphicsGuard = preload("res://graphics_guard.gd")
const GroundVisuals = preload("res://ground_visuals.gd")
const GraphicsLighting = preload("res://graphics_lighting.gd")
const LampHalos = preload("res://lamp_halos.gd")
const LightBeams = preload("res://light_beams.gd")
const ShaderWarmup = preload("res://shader_warmup.gd")
const Rehearsal = preload("res://graphics_rehearsal.gd")
const WebShaders = preload("res://web_shaders.gd")
const AtmosphereFx = preload("res://atmosphere_fx.gd")
const FullScreen = preload("res://full_screen.gd")
const Logbook = preload("res://logbook.gd")
const LogbookPage = preload("res://logbook_page.gd")
const SiteTrials = preload("res://site_trials.gd")
const Hauls = preload("res://hauls.gd")
const NoticeQueue = preload("res://notice_queue.gd")
const SharkBus = preload("res://shark_bus.gd")
const BusPage = preload("res://bus_page.gd")
const BusRoutes = preload("res://bus_routes.gd")
const SHARK_PATH := "res://art/plush_shark.glb"
const BODY_PATH := "res://art/van_body.glb"
const WHEEL_PATH := "res://art/van_wheel.glb"
const BEST_PATH := "user://expedition-best-v2.cfg"
const STOCK_FINAL := 4.625
const LOW_RANGE := 1.94
const YAW_LIMIT := 0.75
const AUTO_UP_LIGHT := 2500.0 # automatic upshift rpm by throttle: light, normal, full
const AUTO_UP_NORMAL := 3250.0
const AUTO_UP_FULL := 3900.0
const AUTO_DOWN_FACTOR := 0.48 # downshift rpm as a share of the upshift rpm (hysteresis)
const AUTO_THROTTLE_TAU_UP := 0.6 # s, smoothing of the throttle that picks the rpm windows: pressing
const AUTO_THROTTLE_TAU_DOWN := 1.0 # and releasing
const AUTO_STOP_SPEED := 1.0 # m/s: below this the box drops straight to first
const AUTO_DOWN_GAP := 120.0 # rpm the next gear must stay above the downshift point
const AUTO_DOWN_CEILING := 0.94 # never downshift into more than this share of max_rpm
const AUTO_SHIFT_PAUSE := 0.75
const AUTO_SLIP_LIMIT := 0.9 # drive_slip_ratio above this blocks upshifts
const AUTO_FORCE_MARGIN := 1.15
const AUTO_DRIVETRAIN_EFFICIENCY := 0.9
const AUTO_ROLLING := 0.03
const STAGES = Course.STAGES
const MODE_NAMES := ["2H", "4H", "4L", "4L+БЛОК"]
const DEFAULT_TRANSFER_MODE := 1 # 4H: both axles, high range, no diff lock

var car: Vehicle
var course: Node3D
var chase: Camera3D
var mode := DEFAULT_TRANSFER_MODE
var stage := 0
var info: Label
var hud_layer: CanvasLayer # the whole HUD, see _make_version_label()
var message: Label
var expires := 0.0
var reverse := false
var shift_cooldown := 0.0
var auto_throttle := 0.0
const ORBIT_MODE := 3
const DRIVER_MODE := 4
const REAR_CABIN_MODE := 5
var body_art: Node3D
var plush: CabinPlush
var grime: VanGrime
var local_wash: Node3D
var cardboard_town: Node3D
var taxi: SharkTaxi
var trailer_rig: TrailerRig
var trailer_button: TouchScreenButton
var trailer_label: Label
const TRAILER_BUTTON := Rect2(679,226,111,40)
var taxi_button: TouchScreenButton
var taxi_button_label: Label
var light_button: TouchScreenButton
var light_button_label: Label
var fog_button: TouchScreenButton
var fog_button_label: Label
var cabin_look := Vector2.ZERO
var cabin_paint: Array[Material] = [] # of the van and of its side door
var cabin_first := false
const ORBIT_DEFAULT_PITCH := PI / 7.0
const ORBIT_DEFAULT_DISTANCE := 7.9
var camera_mode := 0
var orbit_yaw := 0.0
var orbit_pitch := ORBIT_DEFAULT_PITCH
var orbit_distance := ORBIT_DEFAULT_DISTANCE
var orbit_visual_yaw := 0.0
var orbit_visual_pitch := ORBIT_DEFAULT_PITCH
var orbit_visual_distance := ORBIT_DEFAULT_DISTANCE
var camera_touches: Dictionary = {}
var zoom_factor := 1.0
var zoom_visual := 1.0
var mud_fx: MudSpray
var wet_fx: WetSpray
var vehicle_fx: VehicleFx # the dust of the wheels and the exhaust
var flight: CyberFlight
## TEST-ONLY hook: the hill-climb bench clears it to get a traction-control-off run for comparison.
## It can only veto; the 8x8, flight and drift-zone rules below still apply when it is true.
var test_traction_control_allowed := true
var grass_tracks: GrassTracks
var winter: WinterWeather
var day_night: DayNight
var warmup: ShaderWarmup
var graphics: GraphicsSwitch # which graphics are in force, and the way to others
var graphics_menu: GraphicsMenu # null until it is opened for the first time
var menu_hold := false # the game brakes while that menu is open, once the van has nearly stood still
var ground_visuals := GroundVisuals.new()
var lamps: VehicleLamps
var halos: LampHalos # only where the profile has them
var atmosphere: AtmosphereFx # null without haze
var light_beams: LightBeams # the light of the lamps in the air: as the halos
var night_button_label: Label
var garage: GarageFleet
var mountain_fleet: MountainFleet
var axles: AxleArt
var stock_body_collision: CollisionShape3D
var big_body_art: Array[Node3D] = []
var big_hull: Array[CollisionShape3D] = []
var stock_mode_before_hangar := DEFAULT_TRANSFER_MODE
var stock_grime_before_hangar := 0.0
var big_grime := [0.0,0.0]
var garage_button: TouchScreenButton
const GARAGE_BUTTON := Rect2(574,433,88,48)
var drift: DriftKit
var drift_smoke: DriftSmoke
var winter_button_label: Label
var flight_button: TouchScreenButton
var flight_up_button: TouchScreenButton
var flight_down_button: TouchScreenButton
var flight_button_label: Label
var flight_cut_button: TouchScreenButton
var tilt_button: TouchScreenButton
var tilt_button_label: Label
var assist := DrivingAssist.new() # «Прогулка», «Экспедиция», «Симулятор»
var assist_button: TouchScreenButton
var assist_button_label: Label
## Right of НАКЛОН, above ПТФ.
const ASSIST_BUTTON := Rect2(131,312,118,32)
var graphics_button: TouchScreenButton
## Above НАКЛОН: what is set once stands together.
const GRAPHICS_BUTTON := Rect2(23,260,100,32)
var tilt := TiltControl.new() # optional phone-tilt steering, plus climbing in flight
var ground_steer := 0.0 # driver's steering on the ground, -1..1, + is left; keys, buttons and tilt
const FLIGHT_CUT_BUTTON := Rect2(633,315,88,50)
const FLIGHT_BUTTON := Rect2(665,433,75,48)
const FLIGHT_UP_BUTTON := Rect2(725,315,65,50)
const FLIGHT_DOWN_BUTTON := Rect2(795,315,62,50)
## Left column above СВЕТ: 16+ px from every button, well away from the flight cluster on the right.
const TILT_BUTTON := Rect2(23,312,100,32)
## ☰ sits just below the top button row (627..943 x 16..69), left of the minimap (864..943 x 86..222): 8+ px from both.
## The top row keeps its old places; nothing else lives at x 796..860, y 72..130.
const MENU_BUTTON := Rect2(802,78,52,46)
const SCREEN_BUTTON := Rect2(573,273,100,29)
const TOUCH_FILL_REST := 0.34
const TOUCH_FILL_PRESSED := 0.8
const TOUCH_LABEL_REST := 0.5
## What the driver holds down. It is let go when the window loses the focus and, but for the brake keys, while
## «Графика» is open.
const HELD := ["Throttle","drive_backward","touch_throttle","touch_brakes","Steer Left","Steer Right","flight_up","flight_down"]
const BRAKE_KEYS := ["Brakes","Handbrake"]
## No gravity reading (no sensor, or it is not running): tilt stays neutral until one arrives.
const TILT_NO_SENSOR := "Датчик наклона недоступен"
## A browser may have no tilt sensor or keep it from the page (Godot's web build reads none at all):
## there the НАКЛОН button waits for the first reading. A phone app shows it at once and names a missing sensor.
var tilt_answers := not OS.has_feature("web")
const HINT_FONT := 15
const HINT_WIDTH := 361.0 # of the hint line, up to the speed panel
const BUS_HINT_WIDTH := 321.0 # the same for the bus: inside the panel of the hint
var camera_mouse_button := 0
var camera_reserved: Array[Rect2] = []
## Parallel to camera_reserved: the button that owns each rect (null = always reserved). A swipe may start under a hidden button.
var camera_reserved_owner: Array = []
## Phone only: the ☰ menu. Closed at every start and never saved.
var touch_menu_open := false
## Menu buttons whose only extra rule is that the menu is open.
var touch_menu_plain: Array[TouchScreenButton] = []
var menu_label: Label
## The game may take the whole screen: a computer or a browser that allows it.
var can_fullscreen := false
var screen_button_label: Label
var camera_help: Label
var run = Run.new()
var practice := false
var free_mode := true
var full_map := false
var map_page := 0 # of the open panel: 0 map, 1 logbook, 2 bus routes
var logbook := Logbook.new()
var found_places: Dictionary = logbook.places # the same object
## Event counters already entered in the logbook, by logbook key.
var logged_events := {"taxi":0,"washes":0,"houses":0}
## Seconds between two writes of the odometer.
const LOGBOOK_PERIOD := 20.0
var logbook_timer := 0.0
var save_failure_told := false
var discovery_cooldown := 0.0
var map_discovery: Label
var map_popup: Panel
var map_title: Label
var map_legend: Label
var journal: Control
var routes_page: Control
var trials: SiteTrials
var hauls: Hauls
var haul_label: Label
var bus: SharkBus
var notices := NoticeQueue.new() # messages of the trials, the hauls and the bus that wait for their turn
var free_map: Control
var expanded_map: Control
var last_safe := Vector3.ZERO
var last_safe_yaw := PI
var last_safe_towed: RigidBody3D # the trailer behind the van there, if any
var last_safe_trailer := Transform3D() # and how it stood
var safe_timer := 0.0
var world_bounds := Rect2(-720,-550,1440,1400)
var gear_forward := 1
var manual_transmission := false
const SHIFT_DOWN_BUTTON := Rect2(371,433,56,48)
const SHIFT_MODE_BUTTON := Rect2(435,433,70,48)
const SHIFT_UP_BUTTON := Rect2(514,433,56,48)
var gear_minus_button: TouchScreenButton
var gear_plus_button: TouchScreenButton
var gear_mode_label: Label
var tach_text: Label
var tach_fill: ColorRect
var tach_rpm := 0.0
const INSTRUMENT_STEP := 1.0/15.0 # s between writes of the speed and of the tach
var instrument_clock := INSTRUMENT_STEP
var info_shown: Array = [] # the numbers the line under the clock was written from
const TACH_WIDTH := 62.0
var previous_pos := Vector3.ZERO
var route_map: Control
var finish_panel: Panel
var finish_text: Label
var timer: Label
var hint: Label
var drive_bar: ColorRect
var speed_display: Label
var gate_marks: Array[Node3D] = []
var best := 0.0
var wheel_model: PackedScene
var motor_sound: AudioStreamPlayer
var motor_streams := {}
var exhaust_pops: AudioStreamPlayer
var exhaust_crackle: AudioStreamPlayer
var flight_sound: AudioStreamPlayer
var flight_cue: AudioStreamPlayer
var flight_audio_mix := 0.0
var flight_effort := 0.0
var flight_phase := "ground"
var boxer_voice := BoxerAudio.new()
var road_sound: AudioStreamPlayer
var signal_sound: AudioStreamPlayer
var audio_on := true
var touch_ui := false
const HUD_SYMBOLS := preload("res://art/fonts/hud_symbols.ttf")
var flight_far := 560.0 # camera far plane in flight; MobileQuality lowers it with «Экономный»

# The engine's font has no arrows, «☰», «✓» or «✕». A PC and a phone take them from a
# system font; a browser has none, so the web build carries eight glyphs of its own
func _add_symbols() -> void:
    var font := ThemeDB.fallback_font
    if OS.has_feature("web") and font!=null and not font.fallbacks.has(HUD_SYMBOLS):
        font.fallbacks = font.fallbacks+[HUD_SYMBOLS]

func _ready() -> void:
    _add_symbols()
    touch_ui = MobileQuality.handheld() or "--touch" in OS.get_cmdline_user_args()
    can_fullscreen = FullScreen.available()
    FullScreen.keep_landscape()
    _setup_actions()
    if touch_ui:
        tilt.load_setting()
    assist.load_setting()
    graphics = GraphicsSwitch.new()
    graphics.name = "Graphics"
    graphics.begin(_graphics_path())
    WebShaders.hand()
    add_child(graphics)
    course = Course.new()
    course.profile = _graphics_profile() # the forest is batched once, by the size of this profile
    add_child(course)
    logbook.load_from(_logbook_path(),course.exploration_places().map(func(site: Dictionary) -> String: return site["id"]))
    if OS.has_feature("web"):
        # The browser keeps the game's files for playing offline. A newer build on the site waits
        # until every tab is closed, unless the game takes it: the page then reloads with the new files.
        JavaScriptBridge.pwa_update_available.connect(_take_web_update)
        if JavaScriptBridge.pwa_needs_update():
            _take_web_update()
    var world_env := WorldEnvironment.new()
    world_env.environment = Environment.new()
    world_env.environment.background_mode = Environment.BG_SKY
    var skyline := ProceduralSkyMaterial.new()
    skyline.sky_top_color = Color("#567f9f")
    skyline.sky_horizon_color = Color("#bacdd4")
    skyline.ground_horizon_color = Color("#a9bac0")
    skyline.ground_bottom_color = Color("#5d6651")
    skyline.sun_angle_max = 18.0
    var sky := Sky.new()
    sky.sky_material = skyline
    world_env.environment.sky = sky
    world_env.environment.fog_enabled = true
    world_env.environment.fog_light_color = Color("#a9bac0")
    world_env.environment.fog_density = 0.0040
    world_env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    world_env.environment.ambient_light_color = Color("#d4e4ef")
    world_env.environment.ambient_light_energy = 0.55
    add_child(world_env)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-53,-37,0)
    sun.light_energy = 0.92
    sun.shadow_enabled = true
    add_child(sun)
    if ResourceLoader.exists(WHEEL_PATH):
        wheel_model = load(WHEEL_PATH) as PackedScene
    _make_car()
    mud_fx = MudSpray.new()
    mud_fx.name = "WheelMud"
    add_child(mud_fx)
    wet_fx = WetSpray.new()
    wet_fx.name = "WheelWetSpray"
    wet_fx.waves = course.fords
    add_child(wet_fx)
    vehicle_fx = VehicleFx.new()
    vehicle_fx.name = "VehicleFx"
    vehicle_fx.course = course
    vehicle_fx.set_profile(course.profile)
    add_child(vehicle_fx)
    var points := PackedVector3Array()
    for section: Dictionary in STAGES:
        points.append(course.point_at(section["check_z"]))
    run.configure(points)
    _make_gates()
    var record := ConfigFile.new()
    if record.load(BEST_PATH) == OK:
        best = float(record.get_value("expedition", "best_seconds", 0.0))
    chase = Camera3D.new()
    chase.fov = 63.0
    chase.far = SummitLayout.VIEW
    add_child(chase)
    chase.current = true
    _make_ui()
    flight = CyberFlight.new()
    add_child(flight)
    flight.setup(car,course,world_bounds)
    _configure_flight(-1)
    grass_tracks = GrassTracks.new()
    grass_tracks.name = "GrassTireMarks"
    add_child(grass_tracks)
    grass_tracks.setup(car,course)
    winter = WinterWeather.new()
    winter.name = "WinterWeather"
    add_child(winter)
    winter.setup(course,car,body_art,chase,ground_visuals)
    day_night = DayNight.new()
    day_night.name = "DayNight"
    add_child(day_night)
    day_night.setup(world_env.environment,sun)
    if course.fords != null: # the first step of the day paints, so the water has its light from the start
        day_night.repainted.connect(GraphicsLighting.light_fords.bind(course.fords,world_env.environment,sun))
    day_night.repainted.connect(ground_visuals.set_fog.bind(world_env.environment))
    day_night.repainted.connect(func() -> void:
        var level := GraphicsLighting.daylight(world_env.environment,sun)
        wet_fx.set_daylight(level)
        vehicle_fx.set_daylight(level)
        course.get_node("Destinations/SteamEngine").shine(day_night.blend)
        course.summit.set_light(world_env.environment,sun))
    if AtmosphereFx.wanted(_graphics_profile()):
        atmosphere = AtmosphereFx.new()
        atmosphere.name = "Atmosphere"
        add_child(atmosphere)
        atmosphere.setup(world_env.environment,course)
        atmosphere.thickened.connect(ground_visuals.set_fog.bind(world_env.environment))
    lamps = VehicleLamps.new()
    lamps.name = "VehicleLamps"
    car.add_child(lamps)
    lamps.setup(body_art)
    _mount_lamps(-1)
    drift = DriftKit.new()
    drift.name = "DriftKit"
    add_child(drift)
    drift.setup(car,body_art,STOCK_FINAL,LOW_RANGE)
    drift_smoke = DriftSmoke.new()
    drift_smoke.name = "DriftTireSmoke"
    add_child(drift_smoke)
    if DisplayServer.get_name() != "headless":
        _make_audio()
    taxi = SharkTaxi.new()
    taxi.name = "SharkTaxi"
    add_child(taxi)
    taxi.setup(course,car,body_art,_notify)
    if is_instance_valid(taxi.door_art):
        _apply_cabin_glass(taxi.door_art)
        _take_cabin_paint(taxi.door_art)
    grime=VanGrime.new()
    grime.name="VanGrime"
    add_child(grime)
    grime.setup(car,body_art,taxi.door_art)
    course.get_node("LostTemple").watch(car)
    garage=GarageFleet.new()
    garage.name="GarageFleet"
    add_child(garage)
    garage.setup(course,car,body_art,taxi.door_art,grime)
    mountain_fleet = MountainFleet.new()
    mountain_fleet.name = "MountainFleet"
    add_child(mountain_fleet)
    mountain_fleet.setup()
    # The 8×8 that are driven later wear the materials of the parked ones.
    for parked: Node in [garage,mountain_fleet]:
        _share_glass(parked)
    for pad in mountain_fleet.parked:
        GraphicsLighting.shade_van(pad,_graphics_profile().van_shade and not GraphicsProfile.disabled("van_shade"))
    _make_eight_hull()
    if is_instance_valid(body_art):
        axles = AxleArt.new()
        body_art.add_child(axles)
        axles.setup(car,flight)
        # The mud coat is a second draw pass on each beam: the phone goes without it.
        if not MobileQuality.wanted():
            grime.add_gear(axles)
    trailer_rig = TrailerRig.new()
    trailer_rig.name = "TrailerRig"
    add_child(trailer_rig)
    trailer_rig.setup(car,course)
    local_wash=course.get_node("MudWash")
    cardboard_town=course.get_node("CardboardTown")
    trials = SiteTrials.new()
    trials.name = "SiteTrials"
    add_child(trials)
    trials.setup(logbook,notices,car,drift,trailer_rig,cardboard_town)
    hauls = Hauls.new()
    hauls.name = "Hauls"
    add_child(hauls)
    hauls.setup(course,car,trailer_rig,logbook,notices,touch_ui)
    bus = SharkBus.new()
    bus.name = "SharkBus"
    add_child(bus)
    bus.setup(course,car,body_art,taxi.hinge,logbook,notices,touch_ui)
    bus.set_route(BusRoutes.VAN_ROUTE[garage.active_id])
    _open_world()
    # Deferred so props that modules add with call_deferred are covered too.
    _start_graphics.call_deferred(world_env.environment,sun)
    warmup = ShaderWarmup.new()
    warmup.name = "ShaderWarmup"
    add_child(warmup)
    _warm_shaders.call_deferred() # after the phone profile has changed the materials and shadows
    if touch_ui:
        _make_version_label()

func _graphics_profile() -> Dictionary:
    return graphics.profile

## Asks for other graphics in the running game: one of GraphicsSettings.CHOICES. `graphics.settled` tells when
## they are in place.
func apply_graphics(choice: StringName) -> void:
    graphics.request(choice)

func _start_graphics(env: Environment, sun: DirectionalLight3D) -> void:
    if course.fords != null:
        course.fords.beams.assign([lamps.beams[0],lamps.fog_beams[0]])
    graphics.start(self,env,sun)
    if GraphicsGuard.wanted():
        _guard_graphics()

## «Авто» steps down on a slow PC.
func _guard_graphics() -> void:
    var guard := GraphicsGuard.new()
    guard.name = "GraphicsGuard"
    guard.setup(graphics,_notify)
    add_child(guard)

func _warm_shaders() -> void:
    # The cabin lamp reaches the van and what comes near it, and nothing else. On a phone it leaves out the course.
    warmup.beside = find_child("CabinBounce",true,false)
    # What shows up later at the van: the snow, the spray of the ford, the clods, the dust, the smoke and the hover kit.
    for effect: Node in [winter.snow,wet_fx,mud_fx,drift_smoke,vehicle_fx,flight.fx,flight.smoke]:
        warmup.add_tree(effect)
    # Not on any node yet: the tyre tracks, the mud on the van and, without the new ground, the
    # material that the winter lays over it. The new ground shows its snow with its own shader.
    if GraphicsProfile.disabled("ground"):
        warmup.add(winter.snow_mat,winter.layers[0].mesh,warmup.lights(winter.layers[0]))
    # The ground in its own format (COLOR and UV2), not only as the start view shows it.
    warmup.add(winter.layers[0].mesh.surface_get_material(0),winter.layers[0].mesh,warmup.lights(winter.layers[0]))
    for tracks in [grass_tracks,winter.tracks]:
        warmup.add(tracks.mat,tracks.probe_mesh())
    var tree_samples: Node3D = course.get_node("Forest").warm_up_samples() # none with the old look
    warmup.add_tree(tree_samples)
    tree_samples.free()
    warmup.add(grime.coat)
    if course.fords != null:
        warmup.add_tree(course.fords.mesh_of(&"stone")) # the other ford has the same shader
        warmup.add_tree(course.fords.get_node("WheelWaves"))
    if warmup.brief:
        _warm_dark_body()
    for beam in lamps.beams:
        warmup.add_lamp(beam)
    if ShaderWarmup.wanted():
        for part in _warmed_world():
            warmup.add_kinds(part)
        if OS.has_feature("web"):
            warmup.helped = WebShaders.help.bind(get_tree())
            if MobileQuality.wanted(): # the first look at each page of the map was 0.1-0.2 s long
                warmup.panels.assign([0,1,2].map(func(page: int) -> Callable: return _show_map.bind(true,page)))
        # From the chase position, not from where the camera still is before the first frame.
        var at := chase.global_transform
        _camera(1.0)
        await warmup.run(chase)
        chase.global_transform = at
        if full_map:
            _show_map(false)
        WebShaders.stop()
    else:
        warmup.let_go()
        _rehearse_night()
        graphics.started.connect(func() -> void: Rehearsal.give_way(get_viewport()))
        graphics.settled.connect(func(_choice: StringName, _error: Error) -> void: _rehearse_night())

## A PC has no warm-up, and the first night of each start would hold the picture for a second and more: with the headlamps
## all in sight asks for another shader. They are made now, a thing at a time, in a small picture that nobody sees, while
## the game goes on, and once more for other graphics.
func _rehearse_night() -> void:
    if not Rehearsal.draws:
        return
    await RenderingServer.frame_post_draw
    if graphics.busy or lamps.beams[0].visible:
        return
    Rehearsal.run(get_viewport().get_camera_3d(),_night_settings(),get_viewport().scaling_3d_scale,get_viewport().msaa_3d,day_night.sun)

## What the night changes in the shaders, as [object, property, value]: how strong the lamps are does not matter.
func _night_settings() -> Array:
    return (lamps.beams+[lamps.tail_pool]).map(func(lamp: SpotLight3D) -> Array: return [lamp,&"visible",true])

## On its way to the bonnet the camera has the cabin lamp behind it, which then lights nothing of the body. A browser draws
## nothing else at the van without that lamp.
func _warm_dark_body() -> void:
    for part: MeshInstance3D in body_art.find_children("*","MeshInstance3D",true,false) if is_instance_valid(body_art) else []:
        for i in part.mesh.get_surface_count() if part.mesh!=null else 0:
            var paint := part.get_active_material(i) as BaseMaterial3D
            if paint!=null and paint.cull_mode==BaseMaterial3D.CULL_DISABLED and paint.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED:
                warmup.add(paint,part.mesh,false)

## What the warm-up draws besides the things at the van: all the rest of the world. A browser has those shaders ready from
## the list in its page (tools/web/shader_primer.js), and a few at a first sight do not hold its picture, while each one
## here makes every visit longer. Only what comes into sight at once would hold it: the racks of the hangar and the marks
## of the hauls at the first take-off, the fire and the writing of the temple from the air and at its door.
func _warmed_world(web := OS.has_feature("web")) -> Array[Node]:
    if web:
        var temple := course.get_node("LostTemple")
        return [course.get_node("MountainHangar"),hauls,temple.get_node("Flame"),temple.get_node("Glyphs")]
    return [self]

func _setup_actions() -> void:
    var bindings := {
        "Throttle": [KEY_W, KEY_UP], "drive_backward": [KEY_S, KEY_DOWN], "Brakes": [KEY_SPACE],
        "touch_throttle": [], "touch_brakes": [], "touch_reverse": [],
        "Steer Left": [KEY_A, KEY_LEFT], "Steer Right": [KEY_D, KEY_RIGHT],
        "Handbrake": [KEY_CTRL], "mode": [KEY_M], "reset_car": [KEY_R],
        "next_stage": [KEY_TAB], "reverse_car": [KEY_B], "overview": [KEY_C],
        "new_run": [KEY_N], "mute_engine": [KEY_F],
        "switch_mode": [KEY_E], "full_map": [KEY_K], "camera_center": [KEY_V],
        "toggle_transmission": [KEY_G], "gear_up": [KEY_X], "gear_down": [KEY_Z],
        "zoom_in": [KEY_EQUAL, KEY_KP_ADD], "zoom_out": [KEY_MINUS, KEY_KP_SUBTRACT],
        "toggle_flight": [KEY_H], "flight_cut_engines": [KEY_Y], "flight_up": [KEY_SPACE], "flight_down": [KEY_SHIFT],
        "toggle_taxi": [KEY_T], "toggle_winter": [KEY_J], "toggle_night": [KEY_L], "toggle_lights": [KEY_Q], "toggle_fog": [KEY_O], "garage_swap": [KEY_U], "trailer_hitch": [KEY_P], "toggle_tilt": [], "touch_menu": [], "cycle_assist": [KEY_I], "graphics_menu": [KEY_COMMA],
        "toggle_fullscreen": [KEY_ENTER, KEY_KP_ENTER, KEY_F11]
    }
    for i in STAGES.size():
        bindings["stage_" + str(i)] = [KEY_1+i]
    for action: String in bindings:
        if not InputMap.has_action(action):
            InputMap.add_action(action)
        for key in bindings[action]:
            var event := InputEventKey.new()
            event.physical_keycode = key
            InputMap.action_add_event(action,event)

func _make_car() -> void:
    car = Vehicle.new()
    car.name = "Van"
    car.collision_layer = 2
    car.vehicle_mass = 1930.0
    car.max_torque = 218.0
    car.max_rpm = 4700.0
    car.idle_rpm = 800.0
    car.gear_ratios.assign([4.155, 2.265, 1.428, 1.0, 0.88])
    car.final_drive = STOCK_FINAL
    car.torque_curve = Curve.new()
    car.torque_curve.add_point(Vector2(0,0.55))
    car.torque_curve.add_point(Vector2(0.58,1))
    car.torque_curve.add_point(Vector2(1,0.72))
    car.center_of_gravity_height_offset = 0.17
    car.front_tire_radius = 0.36
    car.rear_tire_radius = 0.36
    car.front_spring_length = 0.25
    car.rear_spring_length = 0.25
    car.front_beam_axle = true
    car.rear_beam_axle = true
    car.front_locking_differential_engage_torque = -1.0
    car.rear_locking_differential_engage_torque = -1.0
    car.steering_slip_assist = 0.35
    car.countersteer_assist = 0.0
    car.stability_yaw_strength = 1.4
    car.stability_yaw_ground_multiplier = 2.8
    car.coefficient_of_friction = {"Road": 1.1, "Dirt": 0.63, "Grass": 0.46}
    car.longitudinal_grip_ratio = {"Road": 0.75, "Dirt": 0.83, "Grass": 0.72}
    # GEVP reads one profile for each actual tire contact, not for the chassis.
    for surface: String in ["WetClay","Gravel","Rock"]:
        var wet := surface == "WetClay"
        var rock := surface == "Rock"
        car.coefficient_of_friction[surface] = 0.55 if wet else (0.96 if rock else 0.81)
        car.longitudinal_grip_ratio[surface] = 0.82 if wet else 0.85
        car.rolling_resistance[surface] = 4.2 if wet else (1.9 if rock else 2.8)
        car.tire_stiffnesses[surface] = 0.22 if wet else (0.93 if rock else 0.47)
        car.lateral_grip_assist[surface] = 0.0
    car.coefficient_of_friction["DriftRoad"] = 1.10
    car.longitudinal_grip_ratio["DriftRoad"] = 0.75
    car.rolling_resistance["DriftRoad"] = 1.0
    car.tire_stiffnesses["DriftRoad"] = 0.78
    car.lateral_grip_assist["DriftRoad"] = 0.04
    var col := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(1.86, 1.57, 4.13)
    col.shape = box
    col.position.y = 0.94
    stock_body_collision = col
    car.add_child(col)
    if ResourceLoader.exists(BODY_PATH):
        var model: PackedScene = load(BODY_PATH)
        var graphic: Node3D = model.instantiate()
        graphic.name = "ArtBody"
        car.add_child(graphic)
        body_art = graphic
        _apply_cabin_glass(graphic)
        _take_cabin_paint(graphic)
        GraphicsLighting.shade_van(graphic,_graphics_profile().van_shade and not GraphicsProfile.disabled("van_shade"))
        if ResourceLoader.exists(SHARK_PATH):
            var toy_model: PackedScene = load(SHARK_PATH)
            plush = CabinPlush.new()
            plush.name = "PlushShark"
            graphic.add_child(plush)
            plush.add_child(toy_model.instantiate())
            plush.reset_motion()
        var cabin_light := OmniLight3D.new()
        cabin_light.name = "CabinBounce"
        # Well under the headliner, and it fades slowly: no spot on it, nor through it on the ribs of the roof.
        cabin_light.position = Vector3(0,1.30,.19)
        cabin_light.light_color = Color("#dce8f0")
        cabin_light.light_energy = .30
        cabin_light.omni_range = 2.25
        cabin_light.omni_attenuation = .5
        cabin_light.light_specular = 0.0 # no white dash on the gutter: without a shadow it shines through the roof
        cabin_light.shadow_enabled = false
        graphic.add_child(cabin_light)
    else:
        _temp_body()
    car.front_left_wheel = _wheel(-0.74, -1.15)
    car.front_right_wheel = _wheel(0.74, -1.15)
    car.rear_left_wheel = _wheel(-0.74, 1.15)
    car.rear_right_wheel = _wheel(0.74, 1.15)
    car.position = Vector3(0,0.62,0)
    car.rotation.y = PI
    add_child(car)
    set_mode(DrivingAssist.START_MODES[assist.level],false)

func _apply_cabin_glass(graphic: Node3D) -> void:
    for node in graphic.find_children("*","MeshInstance3D",true,false):
        var mesh_node := node as MeshInstance3D
        for i in mesh_node.mesh.get_surface_count():
            var imported := mesh_node.mesh.surface_get_material(i) as StandardMaterial3D
            if imported == null or not imported.resource_name.begins_with("Clear glazing"):
                continue
            # GLTF BLEND imports as alpha depth prepass in Godot 4.8. The glass
            # must not occlude the seat or an opposite window when seen within.
            var glass := imported.duplicate() as StandardMaterial3D
            glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
            glass.cull_mode = BaseMaterial3D.CULL_DISABLED
            glass.render_priority = 2
            mesh_node.set_surface_override_material(i,glass)

## The glass of the parked vans with the flags of the driven one, or it would be a shader of its own. It looks the
## same: nothing of it is solid enough for the depth prepass it was imported with.
func _share_glass(vans: Node) -> void:
    for part: MeshInstance3D in vans.find_children("*","MeshInstance3D",true,false):
        for i in part.mesh.get_surface_count() if part.mesh!=null else 0:
            var glass := part.get_active_material(i) as StandardMaterial3D
            if glass!=null and glass.resource_name.begins_with("Clear glazing"):
                glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

func _take_cabin_paint(graphic: Node3D) -> void:
    for part: MeshInstance3D in graphic.find_children("*","MeshInstance3D",true,false):
        for i in part.mesh.get_surface_count():
            var material := part.mesh.surface_get_material(i)
            if material!=null and material.resource_name=="cabin":
                material.render_priority = 0
                cabin_paint.append(material)

## Without a depth prepass (phones have none) opaque things are drawn by priority, then distance, then shader. By the
## shader the shell of the van comes before the cabin that hides half of it from the driver: a quarter of the picture
## was shaded twice. So inside the cabin comes first. Outside the shell hides the cabin, and the order stays.
func _draw_cabin_first(first: bool) -> void:
    if cabin_first==first:
        return
    cabin_first = first
    for material in cabin_paint:
        material.render_priority = -1 if first else 0

func _temp_body() -> void:
    var olive := Color("#899965")
    var roof := Color("#bec6a0")
    var window := Color("#314957")
    _box(car,Vector3(1.88,0.82,4.14),Vector3(0,0.56,0),olive)
    _box(car,Vector3(1.8,0.78,4.01),Vector3(0,1.3,0),olive)
    _box(car,Vector3(1.85,0.15,4.02),Vector3(0,1.74,0),roof)
    for side in [-1, 1]:
        for z in [-1.26,-0.23,0.80]:
            _box(car,Vector3(0.03,0.49,0.76),Vector3(side*0.906,1.37,z),window)
        _box(car,Vector3(0.73,0.49,0.035),Vector3(side*0.405,1.37,-2.025),window)
        _box(car,Vector3(0.63,0.41,0.03),Vector3(side*0.37,1.25,2.015),window)
        _box(car,Vector3(0.14,0.16,0.04),Vector3(side*0.74,0.49,2.09),Color("#a44a3d"))
        var light := CylinderMesh.new()
        light.bottom_radius = 0.136
        light.top_radius = 0.136
        light.height = 0.05
        var unit := _mesh(car,light,Vector3(side * 0.64,0.68,-2.085),Color("#e9dcb0"))
        unit.rotation.x = PI/2.0
    _box(car,Vector3(0.86,0.15,0.04),Vector3(0,0.64,-2.10),Color("#263237"))
    for z in [-2.10,2.10]:
        _box(car,Vector3(1.98,0.14,0.20),Vector3(0,0.29,z),Color("#293336"))

func _wheel(x: float, z: float) -> Wheel:
    var w := Wheel.new()
    w.position = Vector3(x,0.0,z)
    w.collision_mask = 1
    w.surface_at_contact = course.tire_surface
    car.add_child(w)
    var visual := Node3D.new()
    w.add_child(visual)
    w.wheel_node = visual
    if wheel_model != null:
        visual.add_child(wheel_model.instantiate())
        return w
    var tire := CylinderMesh.new()
    tire.top_radius = 0.36
    tire.bottom_radius = 0.36
    tire.height = 0.24
    tire.radial_segments = 18
    var m := _mesh(visual,tire,Vector3.ZERO,Color("#242d30"))
    m.rotation.z = PI/2.0
    var hub := CylinderMesh.new()
    hub.top_radius = 0.195
    hub.bottom_radius = 0.195
    hub.height = 0.247
    hub.radial_segments = 16
    var h := _mesh(visual,hub,Vector3.ZERO,Color("#626d68"))
    h.rotation.z = PI/2.0
    for i in 5:
        var angle := TAU * float(i)/5.0
        _box(visual,Vector3(0.26,0.035,0.035),Vector3(0,0.115*cos(angle),0.115*sin(angle)),Color("#c1c5ae"))
    return w

func _mesh(parent_node: Node3D, m: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
    var inst := MeshInstance3D.new()
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = 0.9
    inst.material_override = mat
    inst.mesh = m
    inst.position = pos
    parent_node.add_child(inst)
    return inst

func _box(parent_node: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
    var b := BoxMesh.new()
    b.size = size
    _mesh(parent_node,b,pos,color)

func set_mode(target: int, require_stop := true) -> bool:
    if car.eight_by_eight_variant>=0:
        _notify("8×8 · все восемь колёс ведущие")
        return false
    if require_stop and car.linear_velocity.length() > YAW_LIMIT:
        _notify("Остановись, чтобы переключить раздатку")
        return false
    mode = clampi(target,0,MODE_NAMES.size()-1)
    var lock_diffs := mode == 3
    for axle in car.axles:
        if axle.differential_locked != lock_diffs:
            axle.rotation_split = 0.0
        axle.differential_locked = lock_diffs
    car.front_torque_split = 0.0 if mode == 0 else 0.5
    car.final_drive = STOCK_FINAL * (LOW_RANGE if mode >= 2 else 1.0)
    car.current_torque_split = 0.0
    car.front_axle.is_drive_axle = mode > 0
    car.rear_axle.is_drive_axle = true
    car.drive_wheels.clear()
    car.drive_axles_inertia = 0.0
    car.average_drive_wheel_radius = 0.0
    for axle in car.axles:
        for wheel: Wheel in axle.wheels:
            wheel.is_driven = axle.is_drive_axle
            if wheel.is_driven:
                car.drive_wheels.append(wheel)
                car.drive_axles_inertia += wheel.wheel_moment
                car.average_drive_wheel_radius += wheel.tire_radius
    car.average_drive_wheel_radius /= float(car.drive_wheels.size())
    assist.manual_choice()
    _notify("4L · оба моста заблокированы" if lock_diffs else "Раздатка: " + MODE_NAMES[mode])
    return true

func reset_vehicle() -> void:
    var z: float = STAGES[stage]["z"]
    _teleport(course.point_at(z) + Vector3.UP*0.63, course.yaw_at(z))

func _teleport(pos: Vector3, yaw: float, snap_camera := true) -> void:
    if not is_instance_valid(car):
        return
    if is_instance_valid(flight):
        flight.stop()
    if is_instance_valid(taxi):
        taxi.reset_ride()
    if is_instance_valid(trailer_rig):
        trailer_rig.detach()
        trailer_rig.refresh_hitch()
    if is_instance_valid(trials):
        trials.cancel()
    if is_instance_valid(bus):
        bus.teleported()
    if light_beams!=null:
        light_beams.reset()
    car.transform = Transform3D(Basis(Vector3.UP,yaw),pos)
    PhysicsServer3D.body_set_state(car.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,car.transform)
    car.linear_velocity = Vector3.ZERO
    car.angular_velocity = Vector3.ZERO
    car.sleeping = false
    car.previous_global_position = pos
    car.local_velocity = Vector3.ZERO
    car.current_gear = 0
    car.requested_gear = 0
    car.motor_rpm = car.idle_rpm
    car.throttle_amount = 0
    car.clutch_torque = 0
    car.steering_amount = 0
    car.steering_input = 0
    gear_forward = 1
    shift_cooldown = 0.0
    auto_throttle = 0.0
    reverse = false
    assist.release()
    for wheel: Wheel in car.wheel_array:
        wheel.spin = 0.0
        wheel.max_spring_length = wheel.spring_length
        wheel.previous_global_position = car.transform * wheel.position
        wheel.local_velocity = Vector3.ZERO
        wheel.force_vector = Vector2.ZERO
        wheel.previous_compression = 0.0
    previous_pos = pos
    if is_instance_valid(plush):
        plush.reset_motion()
    if is_instance_valid(mud_fx):
        mud_fx.clear()
    if is_instance_valid(wet_fx):
        wet_fx.clear()
    if is_instance_valid(vehicle_fx):
        vehicle_fx.reset_emitters()
    if is_instance_valid(grass_tracks):
        grass_tracks.cut_paths()
    if is_instance_valid(winter):
        winter.tracks.cut_paths()
    if is_instance_valid(drift) and car.eight_by_eight_variant<0 and (not is_instance_valid(flight) or not flight.active):
        drift.sync_visual_wheels()
    if chase and snap_camera:
        var forward := -car.global_basis.z
        chase.global_position = pos + Vector3.UP * 3.9 - forward * 7.5
        chase.look_at(pos + Vector3.UP * 0.55 + forward*2.7)

func _open_world() -> void:
    if is_instance_valid(mountain_fleet) and mountain_fleet.active>=0:
        _set_eight_variant(-1)
    free_mode = true
    practice = false
    stage = 0
    run.reset()
    set_mode(DrivingAssist.START_MODES[assist.level],false)
    # The free ride starts on the concrete ramp beside the road; a timed run starts on the road.
    _teleport(course.get_node("StartRamp").spawn + Vector3.UP*0.63, PI)
    _remember_place(car.position,PI)
    safe_timer = 0.0
    finish_panel.hide()
    _sync_gates()
    _notify("Куда поедем?  ·  K открыть карту")

func _new_run() -> void:
    if mountain_fleet.active>=0:
        _set_eight_variant(-1)
    free_mode = false
    practice = false
    stage = 0
    run.reset()
    set_mode(DrivingAssist.START_MODES[assist.level],false)
    reset_vehicle()
    finish_panel.hide()
    _sync_gates()
    _notify("Нажми газ, чтобы начать заезд  ·  E свободная езда")

func _train(section: int) -> void:
    if mountain_fleet.active>=0:
        _set_eight_variant(-1)
    free_mode = false
    practice = true
    run.reset()
    stage = clampi(section,0,STAGES.size()-1)
    finish_panel.hide()
    reset_vehicle()
    _sync_gates()
    _notify("Тренировка: " + STAGES[stage]["name"])

## Where R brings the van back to, and the trailer that is behind it there.
func _remember_place(pos: Vector3,yaw: float) -> void:
    last_safe = pos
    last_safe_yaw = yaw
    last_safe_towed = trailer_rig.attached
    if last_safe_towed!=null:
        last_safe_trailer = last_safe_towed.global_transform

func _recover() -> void:
    var towed: RigidBody3D = trailer_rig.attached
    hauls.rescued()
    bus.rescued()
    if free_mode:
        _teleport(last_safe,last_safe_yaw)
        # Left where it was, the trailer could hang in the air, or stand just where the van comes back.
        if towed!=null and towed==last_safe_towed:
            trailer_rig.stand(towed,last_safe_trailer)
        _notify("Возврат к ближайшему безопасному месту")
        return
    if not practice and not run.is_finished():
        run.recover()
        stage = mini(run.done,STAGES.size()-1)
    reset_vehicle()
    _notify("Вернулась к участку: " + STAGES[stage]["short"] + ("   +5 с" if not practice and run.state == Run.State.RUNNING else ""))

func _physics_process(dt: float) -> void:
    if not is_instance_valid(car) or not is_instance_valid(flight):
        return
    if Input.is_action_just_pressed("graphics_menu"):
        _show_graphics(not _graphics_open())
    if _graphics_open():
        _let_go(HELD) # the same arrows choose there
    menu_hold = _graphics_open() and not flight.active and (menu_hold or car.linear_velocity.length() < YAW_LIMIT)
    if Input.is_action_just_pressed("toggle_winter"):
        winter.toggle()
        _notify("Метель. Дворники включены." if winter.enabled else "Летний режим")
    winter.advance(dt,flight.active)
    if Input.is_action_just_pressed("toggle_night"):
        day_night.toggle()
        _notify(("Ночь · фары включены" if lamps.headlights_on else "Ночь · свет выключен (Q)") if day_night.enabled else "День")
    if touch_ui and Input.is_action_just_pressed("touch_menu"):
        _set_touch_menu(not touch_menu_open)
    if touch_ui and Input.is_action_just_pressed("toggle_tilt"):
        tilt.set_enabled(not tilt.enabled)
        if tilt.enabled:
            tilt.calibrate(tilt.gravity_source.call())
            _notify("Наклон телефона: руль, а в полёте ещё и высота" if tilt.is_calibrated() else TILT_NO_SENSOR)
        else:
            _notify("Наклон выключен")
    if Input.is_action_just_pressed("toggle_lights"):
        lamps.set_headlights(not lamps.headlights_on)
        _notify("Свет включён" if lamps.headlights_on else "Свет выключен")
    if Input.is_action_just_pressed("toggle_fog"):
        lamps.set_fog(not lamps.fog_on)
        _notify("Противотуманки включены" if lamps.fog_on else "Противотуманки выключены")
    day_night.advance(dt,winter.haze)
    if atmosphere != null:
        var eye := chase.global_position
        var roofed := eye.y<TempleLayout.LEVEL+TempleLayout.CHAMBER_HEIGHT and TempleLayout.indoors(Vector2(eye.x,eye.z))
        atmosphere.flying = flight.active
        atmosphere.update_weather(day_night.blend,winter.haze,eye,roofed)
    if Input.is_action_just_pressed("switch_mode"):
        if free_mode:
            _new_run()
        else:
            _open_world()
        return
    if Input.is_action_just_pressed("full_map"):
        # closed → map → logbook → routes → closed
        _show_map(not full_map or map_page<2,map_page+1 if full_map else 0)
    if Input.is_action_just_pressed("new_run"):
        if free_mode:
            hauls.rescued() # the restart takes the vehicle away from a trailer too
            bus.rescued()
            _open_world()
        else:
            _new_run()
        return
    if Input.is_action_just_pressed("mode") and not flight.active:
        set_mode((mode + 1)%MODE_NAMES.size())
    if Input.is_action_just_pressed("cycle_assist"):
        _set_assist((assist.level+1)%DrivingAssist.NAMES.size())
    if Input.is_action_just_pressed("next_stage"):
        _train((stage + 1)%STAGES.size())
        return
    for i in STAGES.size():
        if Input.is_action_just_pressed("stage_"+str(i)):
            _train(i)
            return
    if Input.is_action_just_pressed("reset_car"):
        if run.is_finished():
            _new_run()
        else:
            _recover()
        return
    if Input.is_action_just_pressed("garage_swap"):
        _garage_swap()
    if Input.is_action_just_pressed("toggle_taxi"):
        if bus.locked():
            _notify("Подожди, пока закроется дверь")
        elif bus.active():
            bus.leave()
        elif not free_mode or flight.active or car.eight_by_eight_variant>=0:
            _notify("Такси доступно в обычной Буханке на земле")
        elif taxi.locked():
            _notify("Подожди, пока акула закончит посадку")
        else:
            taxi.set_enabled(not taxi.enabled)
    taxi.step(dt,free_mode and not flight.active)
    bus.step(dt,free_mode and not flight.active and car.eight_by_eight_variant<0 and not taxi.enabled,trailer_rig.attached!=null)
    if Input.is_action_just_pressed("trailer_hitch") and free_mode and not flight.active and not full_map:
        _notify("С пассажирами прицеп не цепляют" if bus.active() else trailer_rig.toggle())
        if trailer_rig.attached!=null:
            safe_timer = 3.0 # the place of the coupling is remembered at once, with the trailer
    if Input.is_action_just_pressed("toggle_flight"):
        if bus.active():
            _notify("Сойди с маршрута, чтобы взлететь  ·  "+("☰ → СОЙТИ" if touch_ui else "T"))
        elif trailer_rig.attached != null:
            _notify("Перед взлётом отцепи прицеп")
        elif taxi.enabled:
            _notify("Выключи такси, чтобы взлететь")
        elif not free_mode:
            _notify(_flight_name(false)+" летает только в свободной езде")
        elif flight.active and (flight.engine_cut or flight.drop_flare):
            _notify("Аварийная посадка уже началась")
        elif flight.active:
            flight.toggle_landing()
            _notify("Автопосадка. Замедляюсь." if flight.landing else "Посадка отменена")
        elif not flight.can_start():
            _notify("Выедь из-под крыши, чтобы взлететь")
        else:
            grass_tracks.cut_paths()
            winter.tracks.cut_paths()
            flight.start()
            tilt.calibrate_pitch(tilt.gravity_source.call())
            _notify(_flight_name(false)+": взлёт"+(" · "+TILT_NO_SENSOR if tilt.enabled and not tilt.is_calibrated() else ""))
    if car.eight_by_eight_variant<0 and drift.advance(dt,free_mode and not flight.active,mode,flight.active):
        _notify("Дрифт-пакет разворачивается" if drift.active else "Дрифт-пакет складывается")
    _sync_assist()
    car.traction_control_enabled = test_traction_control_allowed and car.traction_control_max_cut > 0.0 and car.eight_by_eight_variant<0 and not flight.active and drift.blend<0.48
    _discover(dt)
    _step_jobs(dt)
    local_wash.step(dt,car,grime,free_mode and not flight.active,audio_on,_notify)
    _keep_logbook(dt)
    if not flight.active and car.eight_by_eight_variant<0 and is_instance_valid(plush):
        plush.move_with_cabin(dt,body_art.global_transform)
    if flight.active:
        if Input.is_action_just_pressed("flight_cut_engines"):
            if flight.begin_engine_drop():
                _notify("Двигатели выключены. Автопосадка у земли.")
            elif not flight.landing and not flight.engine_cut and not flight.drop_flare:
                _notify("Поднимись выше, чтобы выключить двигатели")
        if Input.is_action_just_pressed("overview"):
            _cycle_camera()
        if Input.is_action_just_pressed("mute_engine"):
            audio_on = not audio_on
        var drive := maxf(Input.get_action_strength("Throttle"),Input.get_action_strength("touch_throttle")) - maxf(Input.get_action_strength("drive_backward"),Input.get_action_strength("touch_brakes"))
        var yaw_stick := Input.get_axis("Steer Right","Steer Left")
        var climb := Input.get_axis("flight_down","flight_up")
        if tilt.enabled and not _graphics_open():
            var lean := tilt.read(tilt.gravity_source.call())
            yaw_stick = clampf(yaw_stick-lean.x,-1.0,1.0) # tilt: + is right, get_axis("Steer Right","Steer Left"): + is left
            climb = clampf(climb+lean.y,-1.0,1.0)
        var result := flight.step(dt,drive,yaw_stick,climb)
        if is_instance_valid(plush):
            plush.move_with_cabin(dt,body_art.global_transform)
        if result == 1:
            var p := car.global_position
            var from_drop := flight.drop_flare
            var roll_out := flight.roll_out
            _teleport(p,flight.yaw,false)
            if from_drop:
                _seed_touchdown_suspension()
                # A drop ends on the move: the van keeps its run and the wheels already turn with the road.
                car.linear_velocity = roll_out
                car.local_velocity = roll_out*car.global_basis
                car.previous_global_position = car.global_position-roll_out*dt
                PhysicsServer3D.body_set_state(car.get_rid(),PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY,roll_out)
                for wheel: Wheel in car.wheel_array:
                    wheel.spin = roll_out.length()/wheel.tire_radius
            _notify("Посадка завершена. Можно ехать.")
        elif result == 2:
            _notify("Слишком неровно для посадки. Найди площадку.")
        return
    var z := car.position.z
    var outside := not world_bounds.grow(-1.5).has_point(Vector2(car.position.x,z)) if free_mode else (absf(car.position.x-course.point_at(z).x)>38.0 or z>float(STAGES[-1]["check_z"])+28.0 or z< -17.0)
    if outside or car.position.y < course.sample(car.position.x,z)-6.0:
        _recover()
        return
    if free_mode:
        safe_timer = safe_timer+dt if SummitLayout.calm(car) else 0.0
        if safe_timer > 2.5 and car.get_wheel_contact_count() >= car.wheel_array.size()-int(car.eight_by_eight_variant>=0) and car.global_basis.y.dot(Vector3.UP) > 0.87 and SummitLayout.may_return(car.global_position,course.land(car.global_position.x,car.global_position.z)) and trailer_rig.upright():
            var flat_heading := -car.global_basis.z
            _remember_place(car.global_position + Vector3.UP * 0.13,atan2(-flat_heading.x,-flat_heading.z))
            safe_timer = 0.0
    if Input.is_action_just_pressed("touch_reverse") or (manual_transmission and Input.is_action_just_pressed("reverse_car")):
        if car.linear_velocity.length() < YAW_LIMIT:
            reverse = not reverse
            if not manual_transmission:
                gear_forward = 1
            car.current_gear = 0
            car.requested_gear = 0
        else:
            _notify("Для заднего хода сначала остановись")
    if Input.is_action_just_pressed("overview"):
        _cycle_camera()
    if Input.is_action_just_pressed("mute_engine"):
        audio_on = not audio_on
    _update_transmission(dt)
    _ford_drag()
    var steering_limit := lerpf(1.0,0.58,smoothstep(4.0,12.0,car.linear_velocity.length()))
    var steering_intent := _ground_steering()
    ground_steer = steering_intent
    if drift.active:
        steering_limit = lerpf(steering_limit,lerpf(0.97,0.48,smoothstep(2.5,6.0,car.linear_velocity.length())),drift.blend)
    car.steering_input = move_toward(car.steering_input,steering_intent * steering_limit,dt*6.2)
    var pedals := _ground_pedals() if not run.is_finished() else Vector2(0.0,0.9)
    # Stop feeding reverse only when the compressed drawbar is about to fold.
    # Forward remains available to straighten the combination.
    if reverse and pedals.x > 0.0 and trailer_rig.reverse_blocked():
        pedals = Vector2(0.0,1.0)
    if car.eight_by_eight_variant<0 and not run.is_finished():
        pedals = _assist_drive(dt,pedals)
    car.throttle_input = pedals.x
    car.brake_input = pedals.y
    if not free_mode and not practice and run.state == Run.State.READY and (car.throttle_input < 0.05 or car.current_gear == 0) and not reverse:
        car.brake_input = 1.0
    car.handbrake_input = Input.get_action_strength("Handbrake")
    if taxi.locked() or bus.locked() or menu_hold:
        car.throttle_input = 0.0
        car.brake_input = 1.0
    if car.eight_by_eight_variant<0:
        drift.assist_ground_slide(steering_intent,car.throttle_input,car.brake_input,car.handbrake_input,reverse)
    if not free_mode and not practice and not run.is_finished():
        if car.throttle_input > 0.05 and car.current_gear > 0:
            run.start_at(car.global_position)
        var gained: int = run.advance(dt,previous_pos,car.global_position)
        if gained > 0:
            _sync_gates()
            if run.is_finished():
                _announce_finish()
            else:
                stage = run.done
                _notify("Отметка %d/%d взята  ·  %s" % [run.done, STAGES.size(), STAGES[stage]["name"]])
                _play_signal("gate")
    previous_pos = car.global_position

func _set_assist(level: int) -> void:
    assist.set_level(level)
    _notify("%s: %s" % [DrivingAssist.NAMES[assist.level],DrivingAssist.NOTES[assist.level]])
    # A standing van also takes the new starting drive; a moving one keeps its own.
    if car.eight_by_eight_variant>=0:
        stock_mode_before_hangar = DrivingAssist.START_MODES[assist.level]
    elif not flight.active and car.linear_velocity.length() < YAW_LIMIT:
        var words := message.text
        set_mode(DrivingAssist.START_MODES[assist.level],false)
        _notify(words)

func _sync_assist() -> void:
    var stock := car.eight_by_eight_variant<0
    var strength := DrivingAssist.YAW_STRENGTHS[assist.level if stock else DrivingAssist.EXPEDITION]
    drift.baseline["stability_yaw_strength"] = strength
    if drift.blend == 0.0:
        car.stability_yaw_strength = strength
    car.traction_control_max_cut = DrivingAssist.SLIP_CUTS[assist.level]

## Automatic transfer case and hill hold for the ordinary 4x4 on the ground.
func _assist_drive(dt: float, pedals: Vector2) -> Vector2:
    var way := -1.0 if reverse else 1.0
    var slope := (-car.global_basis.z).y*way
    var speed := car.linear_velocity.length()
    var grounded := car.get_wheel_contact_count() >= 3
    if drift.active or drift.blend > 0.0:
        assist.release()
        return pedals
    var picked := assist.pick_mode(dt,mode,pedals.x,speed,slope,grounded and pedals.y < 0.1)
    if picked >= 0:
        var back := assist.restore_mode
        set_mode(picked,false)
        assist.restore_mode = back # set_mode counts as the driver's choice, this one is not
        _notify("Прогулка: "+(["включила 2H","вернула 4H","включила пониженную 4L","включила 4L и блокировки"][picked]))
    var load := car.mass
    if is_instance_valid(trailer_rig.attached):
        load += trailer_rig.attached.mass
    var need := load*9.81*maxf(slope,0.0)
    var push := car.clutch_torque*car.get_gear_ratio(car.current_gear)/maxf(car.average_drive_wheel_radius,0.10)*way
    return assist.hold(dt,pedals,speed,slope,push/maxf(need,1.0),grounded)

## Steering keys and buttons plus the phone turned like a wheel; + is left. With the tilt setting
## restored at start the neutral is taken at the first pedal press, when the phone is already in hand.
func _ground_steering() -> float:
    var stick := Input.get_axis("Steer Right","Steer Left")
    if not tilt.enabled or _graphics_open():
        return stick
    var gravity: Vector3 = tilt.gravity_source.call()
    if not tilt.is_calibrated():
        if _ground_pedals()!=Vector2.ZERO:
            tilt.calibrate(gravity)
        return stick
    return clampf(stick-tilt.read(gravity).x,-1.0,1.0)

func _seed_touchdown_suspension() -> void:
    # Contact already exists when we switch to the suspension solver. Seed
    # compression from the surface so the dampers do not see a false impact.
    var space := get_world_3d().direct_space_state
    for wheel: Wheel in car.wheel_array:
        var origin := car.global_transform * wheel.position
        var q := PhysicsRayQueryParameters3D.create(origin,origin+Vector3.DOWN*(wheel.tire_radius+wheel.spring_length+0.02),1,[car.get_rid()])
        var hit := space.intersect_ray(q)
        wheel.max_spring_length=wheel.spring_length
        if not hit.is_empty():
            var length := maxf(0.0,origin.distance_to(hit.position)-wheel.tire_radius)
            wheel.previous_compression=maxf(0.0,(wheel.spring_length-length)*1000.0)

func _make_eight_hull() -> void:
    for specification in [
        [Vector3(1.62,0.25,4.27),Vector3(0,0.16,0)], # low common hull
        [Vector3(1.94,1.56,4.37),Vector3(0,1.11,0)], # van silhouette
        [Vector3(1.91,1.53,1.60),Vector3(0,1.09,-1.34)], # flatbed cab
        [Vector3(2.07,0.44,2.50),Vector3(0,0.57,0.75)] # flatbed tray
    ]:
        var shape := BoxShape3D.new()
        shape.size = specification[0]
        var node := CollisionShape3D.new()
        node.shape = shape
        node.position = specification[1]
        node.disabled = true
        car.add_child(node)
        big_hull.append(node)

## Puts beams, ground pools and fog lamps on the points of the current vehicle (-1 is the stock van).
func _mount_lamps(variant: int) -> void:
    var m := EightArt.lamp_mounts(variant)
    lamps.set_mounts(m.head,m.tail[0].y,m.tail_z,m.reverse)
    lamps.mount_fog(m.fog,m.fog_rear,body_art if variant<0 else big_body_art[variant],m.fog_round)

## Flight name for notices and the HUD: the stock van is the Cyber-Bukhanka, the 8×8 are neutral.
func _flight_name(hud: bool) -> String:
    if car.eight_by_eight_variant>=0:
        return "КИБЕР 8×8" if hud else "Кибер 8×8"
    return "КИБЕРБУХАНКА" if hud else "Кибербуханка"

## Hover engines, clearance box, wheel tuck and banked skin of the current vehicle (-1 is the stock van).
func _configure_flight(variant: int) -> void:
    var p := EightArt.flight_profile(variant)
    var skin: Node3D = body_art if variant<0 else big_body_art[variant]
    flight.configure(skin,p.pods,p.sweep,p.face,p.rim,p.footprint,p.spills)
    vehicle_fx.bind_vehicle(skin,EightArt.exhaust_mount(variant))
    if is_instance_valid(grime):
        grime.follow(skin)

func _set_eight_variant(variant: int) -> void:
    var previous := car.eight_by_eight_variant
    if previous==variant:
        return
    # E, N, Tab or a stage key can swap the vehicle mid-air: restore the current wheels and skin first.
    flight.stop()
    if previous<0:
        stock_grime_before_hangar=grime.level
        stock_mode_before_hangar=mode
        taxi.set_enabled(false)
        drift.advance(1.0,false,mode,false)
    else:
        big_grime[previous]=grime.level
    car.set_eight_by_eight(variant)
    if course.fords != null:
        course.fords.clear_waves() # the other van has other wheels
    if is_instance_valid(body_art):
        body_art.visible = variant<0
    stock_body_collision.set_deferred("disabled",variant>=0)
    for i in big_hull.size():
        var use := variant>=0 and (i==0 or (i==1 and variant==0) or (i>=2 and variant==1))
        big_hull[i].set_deferred("disabled",not use)
    if variant>=0 and big_body_art.is_empty():
        for i in 2:
            var skin := EightArt.body(i)
            car.add_child(skin)
            big_body_art.append(skin)
            grime.add_eight_by_eight(skin)
            winter.add_wipers(skin,EightArt.wiper_mount(i))
            for lens in skin.find_children("*","MeshInstance3D",true,false):
                lamps._material_lenses(lens as MeshInstance3D)
            EightArt.flute_headlamps(skin)
            for pair in EightArt.add_lenses(skin,i):
                lamps.add_lens(pair[0],pair[1])
            if halos!=null:
                halos.add_skin(skin)
    for i in big_body_art.size():
        big_body_art[i].visible=i==variant
    if is_instance_valid(trailer_rig) and trailer_rig.tow_bar != null:
        trailer_rig.detach()
        trailer_rig.refresh_hitch()
    if variant>=0:
        for wheel: Wheel in car.eight_by_eight_wheels:
            if not wheel.wheel_node.has_node("BalloonTyreArt"):
                var art := EightArt.wheel()
                art.name="BalloonTyreArt"
                wheel.wheel_node.add_child(art)
                grime.add_eight_by_eight(art)
        grime.set_grime(big_grime[variant])
        if camera_mode==DRIVER_MODE or camera_mode==REAR_CABIN_MODE:
            camera_mode=0
    else:
        grime.set_grime(stock_grime_before_hangar)
        set_mode(stock_mode_before_hangar,false)
    _mount_lamps(variant)
    _configure_flight(variant)
    garage.update_modes(1.0 if variant>=0 else 0.0,0.0)
    mountain_fleet.set_active(variant,garage.active_id)
    hauls.vehicle_changed(variant,body_art if variant<0 else big_body_art[variant])

func _garage_swap() -> void:
    if not free_mode or flight.active:
        return
    if bus.active():
        _notify("Сначала закончи круг или сойди с маршрута")
        return
    if trailer_rig.attached != null:
        _notify("Перед сменой машины отцепи прицеп")
        return
    var hangar_target := mountain_fleet.candidate(car.global_position)
    if hangar_target>=0:
        if car.linear_velocity.length()>YAW_LIMIT:
            _notify("Остановись, чтобы пересесть")
            return
        if is_instance_valid(taxi.passenger) or taxi.locked():
            _notify("Сначала закончи поездку с пассажиром")
            return
        _set_eight_variant(-1 if hangar_target==MountainFleet.RETURN_TO_STOCK else hangar_target)
        var departure := mountain_fleet.exit_transform(hangar_target)
        var yaw := departure.basis.get_euler().y
        _teleport(departure.origin,yaw)
        _remember_place(departure.origin+Vector3.UP*0.08,yaw)
        safe_timer=0.0
        _notify("Твоя машина: "+mountain_fleet.target_name(hangar_target))
        return
    if car.eight_by_eight_variant>=0:
        _notify("Пересесть обратно можно у горного ангара")
        return
    if garage.is_parking_area(car.global_position):
        return
    var target := garage.candidate(car.global_position)
    if target < 0:
        _notify("Пересесть можно на площадке перед гаражом")
        return
    if car.linear_velocity.length()>YAW_LIMIT:
        _notify("Остановись, чтобы пересесть")
        return
    if is_instance_valid(taxi.passenger) or taxi.locked():
        _notify("Сначала закончи поездку с пассажиром")
        return
    var next_pos := garage.swap_at(target)
    bus.set_route(BusRoutes.VAN_ROUTE[garage.active_id])
    _teleport(next_pos,0.0)
    _remember_place(next_pos+Vector3.UP*0.08,0.0)
    _notify("Твоя Буханка: "+GarageFleet.TRIM_NAMES[garage.active_id])

func _ground_pedals() -> Vector2:
    var keyboard_forward := Input.get_action_strength("Throttle")
    var touch_gas := Input.get_action_strength("touch_throttle")
    var brake := maxf(Input.get_action_strength("Brakes"),Input.get_action_strength("touch_brakes"))
    if manual_transmission:
        return Vector2(maxf(keyboard_forward,touch_gas) * (1.0-brake),brake)

    var keyboard_backward := Input.get_action_strength("drive_backward")
    if keyboard_forward > 0.01 and keyboard_backward > 0.01:
        return Vector2(0.0,1.0)
    if brake >= 0.99:
        return Vector2(0.0,brake)
    var demand := maxf(keyboard_forward,keyboard_backward)
    var want_reverse := keyboard_backward > 0.01
    if demand <= 0.01:
        # Touch keeps the established R selector + GAS button; keyboard W
        # always requests forward regardless of that selector.
        demand = touch_gas
        want_reverse = reverse
    if demand <= 0.01:
        return Vector2(0.0,brake)

    var speed_along_van := car.linear_velocity.dot(-car.global_basis.z)
    var rolling_against_request := speed_along_van > YAW_LIMIT if want_reverse else speed_along_van < -YAW_LIMIT
    if rolling_against_request or (reverse != want_reverse and car.linear_velocity.length() >= YAW_LIMIT):
        return Vector2(0.0,1.0)
    if reverse != want_reverse:
        reverse = want_reverse
        gear_forward = 1
        car.current_gear = -1 if reverse else 1
        car.requested_gear = car.current_gear
    return Vector2(demand * (1.0-brake),brake)

func _discover(dt: float) -> void:
    if not free_mode:
        return
    discovery_cooldown -= dt
    if discovery_cooldown>0.0:
        return
    discovery_cooldown=0.21
    if flight.active and flight.altitude()>22.0:
        return
    var p := Vector2(car.position.x,car.position.z)
    for site: Dictionary in course.exploration_places():
        var id: String = site["id"]
        if not found_places.has(id) and p.distance_squared_to(Vector2(site["x"],site["z"]))<pow(float(site["radius"]),2):
            logbook.mark_place(id)
            var total: int = course.exploration_places().size()
            map_discovery.text = _places_text()
            _notify("Все %d мест найдены!" % total if found_places.size()==total else "Найдено %d / %d: %s  ·  %s" % [found_places.size(),total,site["name"],site["hint"]])
            _play_signal("gate")
            break

func _places_text() -> String:
    return "Места  %d / %d" % [found_places.size(),course.exploration_places().size()]

## Opens the map panel on a page (0 map, 1 logbook, 2 bus routes) or closes it.
func _show_map(open: bool, page := 0) -> void:
    _cancel_orbit_pointer()
    if open:
        _show_graphics(false)
    full_map = open
    map_page = page if open else 0
    map_popup.visible = open
    expanded_map.visible = map_page==0
    journal.visible = map_page==1
    routes_page.visible = map_page==2
    map_title.text = ["КАРТА МЕСТНОСТИ","БОРТЖУРНАЛ","МАРШРУТЫ"][map_page]
    if open:
        map_legend.text = _map_caption()
    if map_page==1:
        _refresh_journal(_journal_sections())
    elif map_page==2:
        _refresh_routes()

func _graphics_open() -> bool:
    return graphics_menu != null and graphics_menu.visible

## Opens or closes the menu «Графика». As with the map the ride goes on, but the pedals and the wheel are let go,
## and a van that stands is held.
func _show_graphics(open: bool) -> void:
    if not open:
        if _graphics_open():
            graphics_menu.close()
        return
    if graphics_menu == null:
        graphics_menu = GraphicsMenu.new()
        graphics_menu.setup(graphics,apply_graphics,_notify,touch_ui)
        map_popup.get_parent().add_child(graphics_menu)
    _show_map(false)
    graphics_menu.open()

func _let_go(actions: Array) -> void:
    for action: String in actions:
        if InputMap.has_action(action): # the window may lose the focus before the game is built
            Input.action_release(action)

## Which key comes next; under the map also the colours that are on it now.
func _map_caption() -> String:
    var again := "КАРТА ещё раз — " if touch_ui else "K — "
    if map_page>0:
        return again+("маршруты" if map_page==1 else "закрыть")
    var parts := PackedStringArray([again+"журнал"])
    if not bus.map_state().is_empty():
        parts.append("Линия — маршрут %d" % bus.route)
    if taxi.enabled:
        parts.append("Голубой — такси")
    parts.append("Янтарный — цель")
    return "   ·   ".join(parts)

func _journal_sections() -> Array:
    return [trials.section(),hauls.section()]

func _refresh_journal(sections: Array) -> void:
    journal.refresh(logbook,course.exploration_places(),sections)

func _refresh_routes() -> void:
    routes_page.refresh(bus.pages(),logbook.count("bus_sharks"),logbook.count("bus_laps"))

## Optional trials at the sites: free roam only, never with a passenger or during a lap of the bus. Hauls: free roam only.
func _step_jobs(dt: float) -> void:
    var eligible := free_mode and not taxi.locked() and not is_instance_valid(taxi.passenger) and not bus.active()
    trials.step(dt,mode,eligible,flight.active)
    hauls.step(dt,free_mode,flight.active)
    if not free_mode:
        notices.clear() # other texts belong there
    var words := notices.step(dt)
    if not words.is_empty():
        _notify(words)
    if trials.improved or hauls.improved or bus.improved:
        trials.improved = false
        hauls.improved = false
        bus.improved = false
        journal.sections = _journal_sections()
        _play_signal("gate")

## Test isolation: tests start with --script and must not write the player's logbook.
func _logbook_path() -> String:
    var args := OS.get_cmdline_args()
    return "user://logbook-test.cfg" if "--script" in args or "-s" in args else Logbook.DEFAULT_PATH

## As the logbook: a test that is started without a HOME of its own leaves the player's choice alone.
func _graphics_path() -> String:
    return "user://graphics-test.cfg" if _logbook_path()!=Logbook.DEFAULT_PATH else GraphicsSettings.PATH

func _keep_logbook(dt: float) -> void:
    _log_distance(dt)
    _log_events()
    logbook_timer += dt
    if logbook_timer>=LOGBOOK_PERIOD:
        logbook_timer = 0.0
        logbook.flush()
    if logbook.save_failed and not save_failure_told:
        save_failure_told = true
        _notify("Бортжурнал не сохраняется: проверь свободное место")

## Speed times time, so a teleport adds nothing.
func _log_distance(dt: float) -> void:
    if flight.active:
        var air := Vector2(flight.velocity.x,flight.velocity.z).length()*dt
        if air>0.0:
            logbook.add("air_m",air)
        return
    var speed := car.linear_velocity.length()
    if speed<=0.3 or car.get_wheel_contact_count()==0:
        return
    var before := logbook.count("ground_m")
    logbook.add("ground_m",speed*dt)
    var km := Logbook.milestone(before,logbook.count("ground_m"))
    if km>0:
        _notify("Пробег: %d км" % km)
        _play_signal("gate")

## Rides, washes and smashed cardboard are saved at once.
func _log_events() -> void:
    _log_event("taxi",taxi.rides)
    _log_event("washes",local_wash.completed)
    _log_event("houses",cardboard_town.broken_total)

func _log_event(stat: String, total: int) -> void:
    var gained: int = total-logged_events[stat]
    if gained>0:
        logged_events[stat] = total
        logbook.add(stat,gained)
        logbook.flush()

func _ford_drag() -> void:
    var p := car.global_position
    if not course.expedition_ford_at(p.x,p.z):
        return
    var water: float = course.ford_water_y()
    if p.y>water+0.65 or car.get_wheel_contact_count()==0:
        return
    var flat := Vector3(car.linear_velocity.x,0,car.linear_velocity.z)
    var depth := clampf(water+0.62-p.y,0.0,0.9)
    car.apply_central_force(-flat*(0.47+depth*1.35)*car.mass)
    
func _manual_shift(delta: int) -> void:
    var selected := -1 if reverse else gear_forward
    var next := clampi(selected + signi(delta),-1,car.gear_ratios.size())
    if next == selected:
        return
    if next < 0:
        if car.linear_velocity.length() >= YAW_LIMIT:
            _notify("Для заднего хода сначала остановись")
            return
        reverse = true
        gear_forward = 0
        return
    var forward_speed := car.linear_velocity.dot(-car.global_basis.z)
    if next > 0 and selected == 0 and forward_speed < -YAW_LIMIT:
        _notify("Перед включением первой остановись")
        return
    if next > 0 and (next < selected or selected == 0):
        var wheel_spin := absf(forward_speed) / maxf(car.average_drive_wheel_radius,0.10)
        var rpm_after := wheel_spin * car.get_gear_ratio(next) * 60.0 / TAU
        if rpm_after > car.max_rpm * 1.05:
            _notify("Высокие обороты для этой передачи")
            return
    reverse = false
    gear_forward = next

## Upshift rpm on the next gear's window by throttle: light 2500, normal 3250, full 3900.
func _upshift_rpm(throttle: float) -> float:
    var t := clampf(throttle,0.0,1.0)
    if t <= 0.3:
        return AUTO_UP_LIGHT
    if t <= 0.6:
        return lerpf(AUTO_UP_LIGHT,AUTO_UP_NORMAL,(t-0.3)/0.3)
    return lerpf(AUTO_UP_NORMAL,AUTO_UP_FULL,(t-0.6)/0.4)

## Drive force at the wheels in the given gear at full throttle, for the rpm that gear would run.
func _drive_force(gear: int, wheel_rpm: float) -> float:
    var ratio := car.get_gear_ratio(gear)
    return car.get_torque_at_rpm(wheel_rpm*ratio)*ratio*AUTO_DRIVETRAIN_EFFICIENCY/maxf(car.average_drive_wheel_radius,0.10)

## Resistance the engine must beat to hold speed: slope, rolling, and a trailer if one is hitched.
func _climb_resistance() -> float:
    var load := car.mass
    if is_instance_valid(trailer_rig) and is_instance_valid(trailer_rig.attached):
        load += trailer_rig.attached.mass
    var slope := clampf((-car.global_basis.z).y,-0.5,0.5)
    return load*9.81*(slope+AUTO_ROLLING)

## Rpm-aware automatic gearbox for the ordinary 4x4 (all driving modes, 4L included).
func _auto_shift(dt: float) -> void:
    shift_cooldown = maxf(0.0,shift_cooldown-dt)
    if gear_forward < 1:
        gear_forward = 1
    var forward_speed := maxf(car.linear_velocity.dot(-car.global_basis.z),0.0)
    var wheel_rpm := forward_speed/maxf(car.average_drive_wheel_radius,0.10)*60.0/TAU
    # This frame's pedal, not car.throttle_input (that is written later in the frame).
    var brake := maxf(Input.get_action_strength("Brakes"),Input.get_action_strength("touch_brakes"))
    var pedal := maxf(maxf(Input.get_action_strength("Throttle"),Input.get_action_strength("drive_backward")),Input.get_action_strength("touch_throttle"))*(1.0-brake)
    # On/off keyboard and touch gas tapped 0.6 s on / 0.6 s off averages near 0.5, the normal
    # window, whose downshift point lies below the next gear's rpm; sustained full gas reaches 1.0
    # in a second or two and kicks down at about 1870 rpm.
    auto_throttle += (pedal-auto_throttle)*(1.0-exp(-dt/(AUTO_THROTTLE_TAU_UP if pedal > auto_throttle else AUTO_THROTTLE_TAU_DOWN)))
    var up_rpm := _upshift_rpm(auto_throttle)
    var down_rpm := up_rpm*AUTO_DOWN_FACTOR
    var top := car.gear_ratios.size()
    var rpm_now := wheel_rpm*car.get_gear_ratio(gear_forward)
    if shift_cooldown > 0.0:
        return
    if gear_forward > 1 and forward_speed < AUTO_STOP_SPEED:
        gear_forward = 1 # stopped dead: one shift straight to first, not a step per pause
        shift_cooldown = AUTO_SHIFT_PAUSE
        return
    if gear_forward < top and rpm_now >= up_rpm:
        var rpm_next := wheel_rpm*car.get_gear_ratio(gear_forward+1)
        # Wheelspin shows in the slip ratio, not in the road speed this uses; stale
        # readings (neutral, 8x8) are zeroed in the vehicle.
        var slipping := car.drive_slip_ratio > AUTO_SLIP_LIMIT
        var holds_speed := _drive_force(gear_forward+1,wheel_rpm) >= _climb_resistance()*AUTO_FORCE_MARGIN
        if rpm_next >= down_rpm+AUTO_DOWN_GAP and not slipping and holds_speed:
            gear_forward += 1
            shift_cooldown = AUTO_SHIFT_PAUSE
    elif gear_forward > 1 and rpm_now < down_rpm:
        if wheel_rpm*car.get_gear_ratio(gear_forward-1) < car.max_rpm*AUTO_DOWN_CEILING:
            gear_forward -= 1
            shift_cooldown = AUTO_SHIFT_PAUSE

func _update_transmission(dt: float) -> void:
    if Input.is_action_just_pressed("toggle_transmission"):
        manual_transmission = not manual_transmission
        if not manual_transmission:
            gear_forward = maxi(1,gear_forward)
        _notify("Ручная КПП" if manual_transmission else "Автоматическая КПП")
    car.automatic_transmission = false
    if manual_transmission:
        var up := int(Input.is_action_just_pressed("gear_up"))
        var down := int(Input.is_action_just_pressed("gear_down"))
        if up != down:
            _manual_shift(up-down)
    elif drift.blend < 0.48 and car.eight_by_eight_variant < 0:
        _auto_shift(dt)
    elif mode >= 2 and drift.blend < 0.48:
        gear_forward = 1 # 8x8 only: it reads current_gear just as a direction sign
    else:
        var speed := car.linear_velocity.length()
        var thresholds := [lerpf(6.8,8.9,drift.blend),lerpf(11.4,14.4,drift.blend),lerpf(16.3,19.5,drift.blend),lerpf(21.7,25.4,drift.blend)]
        if gear_forward < car.gear_ratios.size() and speed > thresholds[gear_forward-1]+0.55:
            gear_forward += 1
        elif gear_forward > 1 and speed < thresholds[gear_forward-2]-1.15:
            gear_forward -= 1
    car.current_gear = -1 if reverse else gear_forward
    car.requested_gear = car.current_gear

func _process(dt: float) -> void:
    if not is_instance_valid(car) or not is_instance_valid(chase) or not is_instance_valid(flight):
        return
    chase.far = flight_far if flight.active else SummitLayout.view_far(chase.global_position,flight_far)
    _camera(dt)
    garage.update_modes(1.0 if car.eight_by_eight_variant>=0 else flight.gear_tuck,drift.blend)
    var signal_turn := ground_steer if not flight.active else 0.0
    lamps.set_airborne(flight.active)
    # The beams turn with the body when it banks or tumbles in the air.
    lamps.transform = flight.tilt if flight.active else Transform3D.IDENTITY
    lamps.advance(dt,day_night.blend, not flight.active and (car.brake_input>0.11 or car.handbrake_input>0.15),not flight.active and car.current_gear<0,signal_turn)
    if is_instance_valid(trailer_rig.attached):
        trailer_rig.trailer_lamps[trailer_rig.attached].mirror(lamps)
    if halos!=null:
        halos.update(day_night.blend)
    if light_beams!=null:
        light_beams.update(dt,day_night.blend,winter.haze,chase.global_position)
    flight.sync_engine_spill(day_night.blend)
    drift_smoke.sample(car,drift.active and drift.blend>0.25 and not flight.active)
    if flight.active:
        mud_fx.advance(dt)
        wet_fx.advance(dt)
    else:
        _update_mud(dt)
        grass_tracks.visible = not winter.enabled and winter.cover <= 0.01
        if grass_tracks.visible:
            grass_tracks.sample_wheels(dt)
        else:
            grass_tracks.cut_paths()
    vehicle_fx.advance(dt,car,winter.haze,flight.active)
    # Each line of the HUD is put together first and written once: one that is another word for a moment is shaped and
    # drawn anew in every frame.
    var help_line := ("Свайп — обзор   ·   щипок — зум" if touch_ui else
        ("H — посадка  ·  Y — выкл. двигатели  ·  Space / Shift — высота" if flight.active else
         "H — взлёт   ·   тяни — обзор   ·   прокрутка / + / − — зум   ·   V — камера сзади"))
    var eight_ground := not touch_ui and car.eight_by_eight_variant>=0 and not flight.active
    if eight_ground:
        help_line = "H — взлёт   ·   A/D — поворот бортами   ·   K — карта   ·   U — пересесть в ангаре   ·   Q — свет · O — ПТФ"
    elif not touch_ui and free_mode and not flight.active:
        help_line += "   ·   T — сойти с маршрута" if bus.active() else "   ·   T — такси"
    if _inside_camera():
        if touch_ui: # Twice, on purpose. A hot weak phone draws this view 4.5 ms of 50 sooner: the work of a new line in each
            camera_help.text = help_line # frame seems to keep the clock of its processor up. See docs/graphics/performance-0.46.md.
        help_line = ("Свайп — оглядеться  ·  ☰ → ВИД — сменить ракурс" if touch_ui else
                            "Тяни мышью — оглядеться  ·  C — сменить ракурс  ·  V — вид сзади")
    if not touch_ui:
        help_line += "   ·   J — зима   ·   L — ночь"
        if not eight_ground:
            help_line += "   ·   Q — свет · O — ПТФ"
        if can_fullscreen and not bus.active(): # with the bus hint the line is already as wide as the screen
            help_line += " · Enter — экран"
    elif is_instance_valid(winter_button_label):
        winter_button_label.text = "МЕТЕЛЬ" if winter.enabled else "ЗИМА"
        night_button_label.text = "ДЕНЬ" if day_night.enabled else "НОЧЬ"
        light_button_label.text = "СВЕТ ✓" if lamps.headlights_on else "СВЕТ"
        fog_button_label.text = "ПТФ ✓" if lamps.fog_on else "ПТФ"
        tilt_button_label.text = "НАКЛОН ✓" if tilt.enabled else "НАКЛОН"
        if is_instance_valid(screen_button_label):
            screen_button_label.text = "ЭКРАН ✓" if FullScreen.on(get_window()) else "ЭКРАН"
        assist_button_label.text = DrivingAssist.NAMES[assist.level].to_upper()
        var panel_open := full_map or _graphics_open() or (is_instance_valid(finish_panel) and finish_panel.visible)
        light_button.visible = touch_menu_open and not panel_open
        fog_button.visible = touch_menu_open and not panel_open
        if not tilt_answers and (tilt.gravity_source.call() as Vector3).length() >= 1.0:
            tilt_answers = true
        tilt_button.visible = touch_menu_open and not panel_open and tilt_answers
        assist_button.visible = touch_menu_open and not panel_open and not flight.active
        graphics_button.visible = touch_menu_open and not panel_open
        for menu_button in touch_menu_plain:
            menu_button.visible = touch_menu_open
    camera_help.text = help_line
    _update_audio(dt)
    expires = maxf(0.0,expires-dt)
    message.visible = expires > 0.0
    var z := car.global_position.z
    var target: float = STAGES[mini(run.done, STAGES.size()-1)]["check_z"]
    var stage_name: String = STAGES[stage]["name"]
    var air_speed := Vector2(flight.velocity.x,flight.velocity.z).length() if flight.active else car.linear_velocity.length()
    instrument_clock += dt
    var instruments_due := instrument_clock >= INSTRUMENT_STEP
    if instruments_due:
        instrument_clock = fmod(instrument_clock,INSTRUMENT_STEP)
        speed_display.text = "%02d" % roundi(air_speed*3.6)
    var rpm := clampf(car.motor_rpm,0.0,car.max_rpm*1.12)
    tach_rpm = lerpf(tach_rpm,rpm,1.0-exp(-12.0*dt))
    if instruments_due:
        tach_text.text = "%d об/мин" % (roundi(tach_rpm/25.0)*25)
    tach_fill.size.x = TACH_WIDTH * clampf(tach_rpm/car.max_rpm,0.0,1.0)
    tach_fill.color = Color("#d2a273") if rpm >= car.max_rpm*0.91 else Color("#8dab95")
    if touch_ui and is_instance_valid(gear_minus_button):
        gear_minus_button.visible = manual_transmission and not flight.active
        gear_plus_button.visible = manual_transmission and not flight.active
        gear_mode_label.text = "РУЧН." if manual_transmission else "АВТО"
        (gear_mode_label.get_parent() as CanvasItem).visible = touch_menu_open and not flight.active
    timer.text = "СВОБОДНАЯ ЕЗДА" if free_mode else ("%s    •    %d/%d" % [_clock(run.total()),run.done,STAGES.size()] if not practice else "ТРЕНИРОВКА")
    if car.eight_by_eight_variant>=0 and free_mode:
        timer.text = MountainFleet.NAMES[car.eight_by_eight_variant].to_upper()
    if drift.active and not flight.active:
        timer.text = "ДРИФТ" if drift.blend > 0.98 else "ДРИФТ-ПАКЕТ"
    tach_fill.visible = not flight.active
    tach_text.visible = not flight.active
    if flight.active:
        timer.text = "СТАБИЛИЗАЦИЯ" if flight.drop_flare else ("ПАДЕНИЕ" if flight.engine_cut else ("ПОСАДКА" if flight.landing else _flight_name(true)))
    _write_info()
    if touch_ui:
        taxi_button.visible = touch_menu_open and free_mode and not flight.active and car.eight_by_eight_variant<0
        taxi_button_label.text = "СОЙТИ" if bus.active() else ("ТАКСИ ✓" if taxi.enabled else "ТАКСИ")
        flight_button.visible = free_mode and not taxi.enabled and (touch_menu_open or flight.active)
        flight_button_label.text = ("АВТО" if flight.engine_cut or flight.drop_flare else ("ОТМЕНА" if flight.landing else "СЕСТЬ")) if flight.active else "ПОЛЁТ"
        var can_maneuver := flight.active and not flight.engine_cut and not flight.drop_flare
        flight_up_button.visible = can_maneuver
        flight_down_button.visible = can_maneuver
        flight_cut_button.visible = touch_menu_open and can_maneuver and not flight.landing
    var stage_hint := stage_name
    if not practice and not run.is_finished():
        stage_hint = "Створ пропущен  ·  вернись" if z > target + 1.5 else stage_name + ("   ·   створ в %d м" % maxi(0,roundi(target-z)))
    var bus_hint := bus.hud() if free_mode and not taxi.enabled else ""
    var hint_line: String = (taxi.hud() if taxi.enabled else (_nearest_place() if bus_hint.is_empty() else bus_hint)) if free_mode else stage_hint
    var hangar_target := mountain_fleet.candidate(car.global_position) if free_mode and not flight.active and not bus.active() else -1
    var garage_target := garage.candidate(car.global_position) if free_mode and not flight.active and not bus.active() and car.eight_by_eight_variant<0 else -1
    if hangar_target>=0 and not is_instance_valid(taxi.passenger):
        var target_name := mountain_fleet.target_name(hangar_target)
        hint_line = ("АНГАР · Остановись напротив: " if car.linear_velocity.length()>YAW_LIMIT else
            ("АНГАР · ПЕРЕСЕСТЬ: " if touch_ui else "АНГАР · U — пересесть: ")) + target_name
    elif garage_target >= 0 and not is_instance_valid(taxi.passenger):
        var trim: String = GarageFleet.TRIM_NAMES[garage.slots[garage_target%3]]
        if car.linear_velocity.length()>YAW_LIMIT:
            hint_line = "ГАРАЖ · Остановись напротив: "+trim
        else:
            hint_line = ("ГАРАЖ · ПЕРЕСЕСТЬ: " if touch_ui else "ГАРАЖ · U — пересесть: ")+trim
    if touch_ui and is_instance_valid(garage_button):
        garage_button.visible = (garage_target>=0 or hangar_target>=0) and car.linear_velocity.length()<=YAW_LIMIT and not is_instance_valid(taxi.passenger)
    var can_tow := free_mode and not flight.active
    trailer_rig.tow_bar.visible = not flight.active
    var tow_status := trailer_rig.status(touch_ui) if can_tow else ""
    var hint_font := HINT_FONT
    var long_hint := bus_hint if hint_line==bus_hint else ""
    var folded := car.current_gear<0 and trailer_rig.reverse_blocked()
    if (bus_hint.is_empty() or bus.elsewhere() or folded) and not tow_status.is_empty() and not taxi.enabled and hangar_target < 0 and garage_target < 0:
        var bay_hint := trials.bay_hint()
        hint_line = tow_status if bay_hint.is_empty() else bay_hint
        long_hint = bay_hint
    # The long hints of the bay and of the bus get a smaller font.
    var hint_room := BUS_HINT_WIDTH if long_hint==bus_hint else HINT_WIDTH
    while not long_hint.is_empty() and hint_font>10 and hint.get_theme_font("font").get_string_size(long_hint,HORIZONTAL_ALIGNMENT_LEFT,-1,hint_font).x>hint_room:
        hint_font -= 1
    if hint.get_theme_font_size("font_size")!=hint_font:
        hint.add_theme_font_size_override("font_size",hint_font)
    var trial_hint := trials.hud()
    if not trial_hint.is_empty() and not taxi.enabled and hangar_target < 0 and garage_target < 0 and tow_status.is_empty():
        hint_line = trial_hint
    hint.text = hint_line
    if is_instance_valid(trailer_button):
        trailer_button.visible = can_tow and not full_map and not tow_status.is_empty() and not bus.active()
        trailer_label.text = "ОТЦЕПИТЬ" if trailer_rig.attached != null else "СЦЕПКА"
    var haul_line: String = hauls.hud()
    haul_label.text = bus.status() if haul_line.is_empty() else haul_line
    haul_label.visible = not haul_label.text.is_empty() and not full_map and not _graphics_open()
    free_map.set_haul(hauls.target())
    expanded_map.set_haul(hauls.target())
    var bus_line := bus.map_state()
    free_map.set_bus(bus_line)
    expanded_map.set_bus(bus_line)
    if free_mode:
        free_map.trailers = trailer_rig.trailers
        expanded_map.trailers = trailer_rig.trailers
        free_map.towed = trailer_rig.attached
        expanded_map.towed = trailer_rig.attached
    free_map.set_taxi(taxi.stops if taxi.enabled and free_mode else [],taxi.target_index)
    expanded_map.set_taxi(taxi.stops if taxi.enabled and free_mode else [],taxi.target_index)
    drive_bar.visible = not free_mode
    drive_bar.size.x = clampf(z / float(STAGES[-1]["check_z"]),0.0,1.0)*319.0
    route_map.visible = not free_mode
    free_map.visible = free_mode
    var facing := -car.global_basis.z
    if free_mode:
        free_map.track(car.global_position,facing)
    else:
        route_map.track(car.global_position,run.done)
    if full_map:
        expanded_map.track(car.global_position,facing)
        if map_page==1:
            _refresh_journal(journal.sections) # they change only with a new record
        elif map_page==2:
            _refresh_routes()
        else:
            map_legend.text = _map_caption()

## The line under the clock, written only when one of its numbers changes.
func _write_info() -> void:
    var eight := car.eight_by_eight_variant>=0
    var numbers: Array = [roundi(flight.altitude())] if flight.active else [eight,mode,assist.restore_mode>=0,reverse,car.current_gear,manual_transmission,car.get_wheel_contact_count(),car.wheel_array.size()]
    if numbers==info_shown:
        return
    info_shown = numbers
    if flight.active:
        info.text = "ВЫСОТА  %d м" % numbers[0]
        return
    var drive_gear := "R" if reverse else ("N" if car.current_gear == 0 else str(car.current_gear))
    var trans := "М" if manual_transmission else "А"
    if assist.restore_mode>=0 and not eight:
        info.text = "%s  АВТО  ·  %s%s" % [MODE_NAMES[mode],trans,drive_gear]
    else:
        info.text = "%s  ·  %s%s  ·  %d/%d" % ["8×8" if eight else MODE_NAMES[mode],trans,drive_gear,car.get_wheel_contact_count(),car.wheel_array.size()]

func _cancel_orbit_pointer() -> void:
    camera_mouse_button = 0
    camera_touches.clear()

func _orbit_allowed() -> bool:
    return is_instance_valid(chase) and not full_map and not _graphics_open() and (not is_instance_valid(finish_panel) or not finish_panel.visible)

func _enter_orbit() -> void:
    if camera_mode != ORBIT_MODE:
        camera_mode = ORBIT_MODE
        orbit_yaw = 0.0
        orbit_pitch = ORBIT_DEFAULT_PITCH
        orbit_distance = ORBIT_DEFAULT_DISTANCE * zoom_factor
        orbit_visual_yaw = orbit_yaw
        orbit_visual_pitch = orbit_pitch
        orbit_visual_distance = orbit_distance

func _inside_camera() -> bool:
    return is_instance_valid(body_art) and car.eight_by_eight_variant<0 and (camera_mode == DRIVER_MODE or camera_mode == REAR_CABIN_MODE)

func _cycle_camera() -> void:
    match camera_mode:
        0,1:
            camera_mode += 1
        2:
            camera_mode = DRIVER_MODE if is_instance_valid(body_art) and car.eight_by_eight_variant<0 else 0
        DRIVER_MODE:
            camera_mode = REAR_CABIN_MODE
        _:
            camera_mode = 0
    cabin_look = Vector2.ZERO
    _cancel_orbit_pointer()

func _orbit_motion(delta: Vector2) -> void:
    if delta.is_zero_approx():
        return
    if _inside_camera():
        cabin_look.x = clampf(cabin_look.x-delta.x*.006,-1.03,1.03)
        cabin_look.y = clampf(cabin_look.y-delta.y*.006,-.53,.39)
        return
    _enter_orbit()
    orbit_yaw = wrapf(orbit_yaw - delta.x * 0.0075,-PI,PI)
    orbit_pitch = clampf(orbit_pitch + delta.y * 0.005,deg_to_rad(8.0),deg_to_rad(72.0))

func _change_zoom(multiplier: float) -> void:
    if is_finite(multiplier) and multiplier > 0.0:
        zoom_factor = clampf(zoom_factor * multiplier,0.58,1.75)
        orbit_distance = ORBIT_DEFAULT_DISTANCE * zoom_factor

func _unhandled_input(event: InputEvent) -> void:
    # Here and not in `_process`: a browser gives the screen only inside the handler of a key or a touch.
    if event.is_action_pressed("toggle_fullscreen"):
        if can_fullscreen:
            FullScreen.toggle(get_window())
        elif is_instance_valid(screen_button_label):
            _notify(FullScreen.HOME_SCREEN_HINT)
        get_viewport().set_input_as_handled()
        return
    if event.is_action_pressed("camera_center"):
        camera_mode = 0
        _cancel_orbit_pointer()
        get_viewport().set_input_as_handled()
        return
    if _orbit_allowed():
        if event.is_action_pressed("zoom_in") or event.is_action_pressed("zoom_out"):
            _change_zoom(0.89 if event.is_action_pressed("zoom_in") else 1.0/0.89)
            get_viewport().set_input_as_handled()
            return
        if event is InputEventMagnifyGesture:
            var factor: float = event.factor
            if factor > 0.0:
                _change_zoom(1.0/clampf(factor,0.5,2.0))
            get_viewport().set_input_as_handled()
            return
    if event is InputEventMouseButton:
        var button: int = event.button_index
        if not event.pressed and button == camera_mouse_button:
            camera_mouse_button = 0
            return
        if touch_ui or not _orbit_allowed() or not event.pressed:
            return
        if button == MOUSE_BUTTON_LEFT or button == MOUSE_BUTTON_RIGHT:
            camera_mouse_button = button
            get_viewport().set_input_as_handled()
        elif button == MOUSE_BUTTON_WHEEL_UP or button == MOUSE_BUTTON_WHEEL_DOWN:
            var power := clampf(event.factor,0.23,3.0)
            var step := 0.89 if button == MOUSE_BUTTON_WHEEL_UP else 1.0/0.89
            _change_zoom(pow(step,power))
            get_viewport().set_input_as_handled()
    elif event is InputEventMouseMotion and camera_mouse_button != 0 and not touch_ui:
        var needed := MOUSE_BUTTON_MASK_LEFT if camera_mouse_button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
        if not (event.button_mask & needed):
            camera_mouse_button = 0
        elif _orbit_allowed():
            _orbit_motion(event.relative)
            get_viewport().set_input_as_handled()
    elif event is InputEventScreenTouch:
        if not event.pressed:
            camera_touches.erase(event.index)
            return
        if not touch_ui or not _orbit_allowed() or camera_touches.size() >= 2:
            return
        for i in camera_reserved.size():
            var owner_button = camera_reserved_owner[i] if i<camera_reserved_owner.size() else null
            if owner_button!=null and (not is_instance_valid(owner_button) or not owner_button.visible):
                continue
            if camera_reserved[i].has_point(event.position):
                return
        for extra in [[gear_plus_button,SHIFT_UP_BUTTON.grow(6.0)],[gear_minus_button,SHIFT_DOWN_BUTTON.grow(6.0)],[garage_button,GARAGE_BUTTON],[flight_button,FLIGHT_BUTTON.grow(5.0)],
                [flight_cut_button,FLIGHT_CUT_BUTTON.grow(3.0)],[flight_up_button,FLIGHT_UP_BUTTON.grow(5.0)],[flight_down_button,FLIGHT_DOWN_BUTTON.grow(5.0)]]:
            if is_instance_valid(extra[0]) and extra[0].visible and extra[1].has_point(event.position):
                return
        camera_touches[event.index] = event.position
    elif event is InputEventScreenDrag and touch_ui and camera_touches.has(event.index) and _orbit_allowed():
        var previous: Vector2 = camera_touches[event.index]
        var now: Vector2 = event.position
        camera_touches[event.index] = now
        if camera_touches.size() == 2:
            for index in camera_touches:
                if index != event.index:
                    var other: Vector2 = camera_touches[index]
                    var distance := previous.distance_to(other)
                    var next := now.distance_to(other)
                    if distance >= 20.0 and next >= 20.0:
                        _change_zoom(clampf(distance/next,0.72,1.38))
                    break
        else:
            _orbit_motion(event.relative)
        get_viewport().set_input_as_handled()

func _mud_strength(surface: String, rolling: float, vehicle_speed: float, power: float, grounded: bool) -> float:
    if not grounded or power < 0.18 or (surface != "Dirt" and surface != "Grass" and surface != "WetClay"):
        return 0.0
    var overspin := absf(rolling) - absf(vehicle_speed)
    return smoothstep(0.95,4.35,overspin)*smoothstep(0.18,0.78,power)

func _update_mud(dt: float) -> void:
    if not is_instance_valid(mud_fx):
        return
    wet_fx.water_sources = 0
    for i in car.wheel_array.size():
        var wheel: Wheel = car.wheel_array[i]
        var on_ground := is_instance_valid(wheel.last_collider) and wheel.is_colliding() and wheel.spring_force > 28.0 and wheel.last_collision_normal.dot(Vector3.UP) > 0.44
        var rolling := wheel.spin * wheel.tire_radius
        var surface := "Road" if course.town_asphalt(wheel.last_collision_point.x,wheel.last_collision_point.z) else wheel.surface_type
        if on_ground and _wet_contact(i,wheel,surface,rolling,dt):
            mud_fx.reset_wheel(i)
            continue
        wet_fx.reset_wheel(i)
        # One effect for one contact: dry ground gives dust and no clods.
        var power := car.throttle_input if car.current_gear != 0 and car.drive_wheels.has(wheel) else 0.0
        if on_ground and vehicle_fx.push_contact(i,wheel,surface,power,winter.cover):
            mud_fx.reset_wheel(i)
            continue
        var score := _mud_strength(surface,rolling,wheel.local_velocity.z,car.throttle_input,on_ground and car.current_gear != 0 and car.drive_wheels.has(wheel))
        if score < 0.018:
            mud_fx.reset_wheel(i)
            continue
        var normal := wheel.last_collision_normal.normalized()
        var back := wheel.global_basis.z.slide(normal).normalized() * signf(rolling)
        var hit := wheel.last_collision_point + normal*0.052
        mud_fx.emit_wheel(i,hit,normal,back,absf(rolling),score,dt,wheel.surface_type == "Grass")
    mud_fx.advance(dt)
    wet_fx.advance(dt)

func _wet_contact(index: int, wheel: Wheel, surface: String, rolling: float, dt: float) -> bool:
    var point := wheel.last_collision_point
    var normal := wheel.last_collision_normal.normalized()
    var vel := car.linear_velocity+car.angular_velocity.cross(point-car.global_position)
    var planar := Vector3(vel.x,0,vel.z)
    var speed := planar.length()
    var slip := maxf(0.0,absf(rolling)-absf(vel.dot(wheel.global_basis.z)))
    var water: float = course.water_y_at_contact(point)
    if not is_finite(water) and surface!="WetClay":
        return false
    var fullness := absf(rolling) if car.drive_wheels.has(wheel) else 0.0
    if speed<.22 and fullness<.55:
        wet_fx.reset_wheel(index)
        return true
    var normal_plane := Vector3.UP if is_finite(water) else normal
    var back := -planar.slide(normal_plane).normalized() if speed>=.22 else wheel.global_basis.z.slide(normal_plane).normalized()*signf(rolling)
    if back.length_squared()<.5:
        back=Vector3.BACK
    var out := car.global_basis.x.slide(normal_plane).normalized()*signf(wheel.position.x)
    if is_finite(water):
        wet_fx.water(index,Vector3(point.x,water+.026,point.z),back,out,maxf(speed,fullness*.57),water-point.y,dt,planar)
    else:
        wet_fx.mud(index,point+normal*.065,normal,back,out,speed,slip,dt)
    return true

func _keep_camera_in_front_of_hit(start: Vector3, finish: Vector3) -> Vector3:
    var query := PhysicsRayQueryParameters3D.create(start,finish,1,[car.get_rid()])
    var result := get_world_3d().direct_space_state.intersect_ray(query)
    if not result.is_empty():
        return result["position"] + (start-finish).normalized()*0.22 + Vector3.UP*0.16
    return finish

func _camera(dt: float) -> void:
    var forward := -car.global_basis.z
    var projected := Vector3(forward.x,0,forward.z)
    if projected.length_squared() < 0.04:
        projected = Vector3.BACK
    forward = projected.normalized()
    var pos := car.global_position
    zoom_visual = lerpf(zoom_visual,zoom_factor,1.0-exp(-11.0*dt))
    var target_fov := 63.0
    if camera_mode == 2:
        target_fov = clampf(63.0*zoom_visual,35.0,91.0)
    if _inside_camera():
        target_fov = clampf((69.0 if camera_mode == DRIVER_MODE else 59.0)*zoom_visual,39.0,88.0)
    chase.fov = lerpf(chase.fov,target_fov,1.0-exp(-12.0*dt))
    chase.near = .035 if _inside_camera() else .075
    _draw_cabin_first(_inside_camera())
    if _inside_camera():
        var rear := camera_mode == REAR_CABIN_MODE
        var seat := Vector3(.09,1.395,-.73) if rear else Vector3(-.48,1.35,-1.235)
        var bearing := Basis(Vector3.UP,cabin_look.x+(PI if rear else 0.0))
        var local_view := bearing * Basis(Vector3.RIGHT,cabin_look.y+(-.237 if rear else -.19))
        chase.global_transform = body_art.global_transform * Transform3D(local_view,seat)
        return
    if camera_mode == ORBIT_MODE:
        var blend := 1.0-exp(-14.0*dt)
        orbit_visual_yaw = lerp_angle(orbit_visual_yaw,orbit_yaw,blend)
        orbit_visual_pitch = lerpf(orbit_visual_pitch,orbit_pitch,blend)
        orbit_visual_distance = lerpf(orbit_visual_distance,orbit_distance,blend)
        var radial := (-forward).rotated(Vector3.UP,orbit_visual_yaw)
        var focus := pos + Vector3.UP*0.79
        var around := (radial*cos(orbit_visual_pitch) + Vector3.UP*sin(orbit_visual_pitch))*orbit_visual_distance
        chase.global_position = _keep_camera_in_front_of_hit(focus,focus+around)
        if chase.global_position.distance_squared_to(focus) > 0.0025:
            chase.look_at(focus)
        return
    var towing := trailer_rig.attached != null
    var back := (10.4 if camera_mode == 1 else 7.45)*zoom_visual + (4.7 if towing else 0.0)
    var up := (7.5 if camera_mode == 1 else 3.7)*lerpf(1.0,zoom_visual,0.78)+(1.1 if towing else 0.0)
    if TempleLayout.indoors(Vector2(pos.x,pos.z)) and pos.y < TempleLayout.FLOOR_TOP+TempleLayout.TUNNEL_HEIGHT:
        # Under the stone vault the camera stays below the ceiling and close behind.
        back = minf(back,6.2 + (3.6 if towing else 0.0))
        up = minf(up,3.3)
    var desired := pos - forward * back + Vector3.UP * up
    var target := pos + forward * (-0.9 if towing else 2.4) + Vector3.UP * 0.63
    var smoothing := 6.5
    if camera_mode == 2:
        desired = car.to_global(Vector3(0,1.53,-2.27))
        target = desired + forward * 15.0 + Vector3.DOWN * 0.11
        smoothing = 16.0
    else:
        var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.15, desired,1)
        var result := get_world_3d().direct_space_state.intersect_ray(query)
        if result.has("position"):
            desired = result["position"]+Vector3.UP * 0.35
    chase.global_position = chase.global_position.lerp(desired,1.0-exp(-smoothing*dt))
    chase.look_at(target)

func _announce_finish() -> void:
    _show_map(false)
    _show_graphics(false)
    var current: float = run.total()
    var new_best := best <= 0.0 or current < best
    if new_best:
        var record := ConfigFile.new()
        record.set_value("expedition", "best_seconds", current)
        if record.save(BEST_PATH) == OK:
            best = current
    finish_text.text = "%s

Время   %s
Эвакуации   %d  ·  +%d с
Рекорд   %s

%s  —  новый заезд" % [
        "НОВЫЙ РЕКОРД" if new_best else "ЭКСПЕДИЦИЯ ЗАВЕРШЕНА", _clock(current),run.rescues,run.rescues*5,
        _clock(best) if best > 0.0 else "—","☰ → СБРОС" if touch_ui else "N / ↻"]
    finish_panel.show()
    _play_signal("finish")

func _clock(value: float) -> String:
    var centi := maxi(0,roundi(value*100.0))
    return "%02d:%02d.%02d" % [centi/6000, (centi/100)%60, centi%100]

func _notify(s: String) -> void:
    if message:
        message.text = s
        expires = 3.0

func _sync_gates() -> void:
    for i in gate_marks.size():
        gate_marks[i].visible = not free_mode and not practice and i >= run.done

func _make_gates() -> void:
    for i in STAGES.size():
        var z: float = STAGES[i]["check_z"]
        var c: Vector3 = course.point_at(z)
        var gate := Node3D.new()
        gate.name = "Gate%02d" % (i+1)
        gate.position = c
        add_child(gate)
        gate_marks.append(gate)
        var hue := Color("#d6aa61") if i < STAGES.size()-1 else Color("#9ccb91")
        for side in [-1,1]:
            var x: float = side * 3.14
            var y: float = course.sample(c.x+x,z)-c.y
            _box(gate,Vector3(.14,3.8,.14),Vector3(x,y+1.9,0),Color("#394d47"))
            _box(gate,Vector3(.26,.65,.25),Vector3(x,y+1.1,0),hue)
            _box(gate,Vector3(.26,.50,.25),Vector3(x,y+2.35,0),hue)
        _box(gate,Vector3(6.56,.54,.11),Vector3(0,3.6,0),Color("#303f35"))
        var sign_text := Label3D.new()
        sign_text.text = "%02d   /   %s" % [i+1,STAGES[i]["short"].to_upper()] if i < STAGES.size()-1 else "БАЗА  /  ФИНИШ"
        sign_text.modulate = hue
        sign_text.outline_size = 0
        sign_text.font_size = 44
        sign_text.pixel_size = 0.009
        sign_text.position = Vector3(0,3.6,-0.064)
        sign_text.rotation.y = PI
        gate.add_child(sign_text)

func _panel(parent_node: Node, at: Vector2, dimensions: Vector2, color: Color) -> Panel:
    var p := Panel.new()
    p.position = at
    p.size = dimensions
    p.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var bg := StyleBoxFlat.new()
    bg.bg_color = color
    bg.set_corner_radius_all(10)
    p.add_theme_stylebox_override("panel",bg)
    parent_node.add_child(p)
    return p

func _make_ui() -> void:
    hud_layer = CanvasLayer.new()
    add_child(hud_layer)
    var canvas := hud_layer
    var top := _panel(canvas,Vector2(16,12),Vector2(345,71),Color(0.06,0.13,0.13,0.91))
    var title := _label("БУХАНКА   /   ЛЕСНАЯ ЭКСПЕДИЦИЯ",Vector2(12,6),17)
    title.modulate = Color("#e6bc7e")
    top.add_child(title)
    hint = _label("",Vector2(12,30),HINT_FONT)
    top.add_child(hint)
    var track := ColorRect.new()
    track.color = Color("#41544b")
    track.position = Vector2(12,57)
    track.size = Vector2(319,4)
    track.mouse_filter = Control.MOUSE_FILTER_IGNORE
    top.add_child(track)
    drive_bar = ColorRect.new()
    drive_bar.color = Color("#deb97b")
    drive_bar.position = track.position
    drive_bar.size = Vector2(0,4)
    drive_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
    top.add_child(drive_bar)
    var instrument := _panel(canvas,Vector2(395,12),Vector2(217,70),Color(0.06,0.13,0.13,0.91))
    speed_display = _label("00",Vector2(10,4),33)
    instrument.add_child(speed_display)
    instrument.add_child(_label("КМ/Ч",Vector2(14,46),11))
    timer = _label("",Vector2(75,10),14) # the widest word is «СВОБОДНАЯ ЕЗДА»
    instrument.add_child(timer)
    info = _label("",Vector2(75,32),12)
    info.modulate = Color("#a6c3a6")
    instrument.add_child(info)
    var tach_track := ColorRect.new()
    tach_track.position = Vector2(75,56)
    tach_track.size = Vector2(TACH_WIDTH,3)
    tach_track.color = Color("#405850")
    tach_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
    instrument.add_child(tach_track)
    tach_fill = ColorRect.new()
    tach_fill.position = tach_track.position
    tach_fill.size = Vector2(0,3)
    tach_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
    instrument.add_child(tach_fill)
    tach_text = _label("",Vector2(140,50),10)
    tach_text.size = Vector2(68,16)
    tach_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    tach_text.modulate = Color("#a8bbb0")
    instrument.add_child(tach_text)
    var minimap := _panel(canvas,Vector2(864,86),Vector2(79,136),Color(0.06,0.13,0.13,0.86))
    route_map = RouteMap.new()
    route_map.size = minimap.size
    route_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
    minimap.add_child(route_map)
    route_map.setup(course,STAGES)
    world_bounds = _course_bounds()
    var route_line := PackedVector3Array()
    for s in 101:
        route_line.append(course.point_at(float(STAGES[-1]["check_z"])*s/100.0))
    free_map = FreeMap.new()
    free_map.size = minimap.size
    free_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
    minimap.add_child(free_map)
    free_map.setup(world_bounds,_course_paths(),_course_places(),route_line,false)
    free_map.discovered = found_places
    message = _label("",Vector2(26,91),16)
    if touch_ui: # long texts end left of MENU_BUTTON
        message.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
        message.size.x = MENU_BUTTON.position.x-8.0-message.position.x
    canvas.add_child(message)
    haul_label = _label("",Vector2(26,113),14)
    haul_label.modulate = Color("#e6bc7e")
    haul_label.hide()
    canvas.add_child(haul_label)
    var help := _label("W / ↑ вперёд  ·  S / ↓ назад  ·  Space тормоз  ·  Ctrl ручник  ·  G КПП  ·  Z / X передачи  ·  E режим  ·  K карта  ·  M раздатка  ·  I помощь  ·  «,» графика",Vector2(20,501),12)
    if not touch_ui:
        canvas.add_child(help)
    else:
        help.free()
    camera_help = _label("",Vector2(350 if touch_ui else 20,506 if touch_ui else 520),12)
    canvas.add_child(camera_help)
    var controls := [
        ["Steer Left","ВЛЕВО",Vector2(23,416),Vector2(91,88),true],
        ["Steer Right","ВПРАВО",Vector2(124,416),Vector2(91,88),true],
        ["touch_brakes","ТОРМОЗ",Vector2(744,416),Vector2(91,88),true],
        ["touch_throttle","ГАЗ",Vector2(845,396),Vector2(91,108),true],
        ["touch_reverse","R",Vector2(874,305),Vector2(60,55),true],
        ["mode","РАЗДАТКА",Vector2(627,16),Vector2(127,53),false],
        ["overview","ВИД",Vector2(761,16),Vector2(57,53),false],
        ["switch_mode","РЕЖИМ",Vector2(824,16),Vector2(61,53),false],
        ["reset_car","СБРОС",Vector2(891,16),Vector2(52,53),false],
        ["full_map","КАРТА",Vector2(859,229),Vector2(84,39),false]
    ]
    for item in controls:
        var control_button := _touch(canvas,item[0],item[1],item[2],item[3],item[4])
        _reserve(control_button,Rect2(item[2],item[3]).grow(6.0))
        if not item[4]:
            touch_menu_plain.append(control_button)
    if touch_ui:
        var menu_button := _touch(canvas,"touch_menu","☰",MENU_BUTTON.position,MENU_BUTTON.size)
        menu_label = menu_button.get_child(1) as Label
        menu_label.add_theme_font_size_override("font_size",26)
        _reserve(menu_button,MENU_BUTTON.grow(6.0))
    var taxi_rect := Rect2(859,273,84,29)
    taxi_button = _touch(canvas,"toggle_taxi","ТАКСИ",taxi_rect.position,taxi_rect.size)
    taxi_button_label = taxi_button.get_child(1) as Label
    _reserve(taxi_button,taxi_rect.grow(6.0))
    if touch_ui:
        var winter_rect := Rect2(769,273,84,29)
        var winter_button := _touch(canvas,"toggle_winter","ЗИМА",winter_rect.position,winter_rect.size)
        winter_button_label = winter_button.get_child(1) as Label
        _reserve(winter_button,winter_rect.grow(4.0))
        touch_menu_plain.append(winter_button)
        var night_rect := Rect2(679,273,84,29)
        var night_button := _touch(canvas,"toggle_night","НОЧЬ",night_rect.position,night_rect.size)
        night_button_label = night_button.get_child(1) as Label
        _reserve(night_button,night_rect.grow(4.0))
        touch_menu_plain.append(night_button)
        # An iPhone's browser cannot give the screen: there the button tells how to get it, until the game is on the home screen.
        if not FullScreen.given() and (can_fullscreen or OS.has_feature("web")):
            var screen_button := _touch(canvas,"toggle_fullscreen","ЭКРАН",SCREEN_BUTTON.position,SCREEN_BUTTON.size)
            screen_button_label = screen_button.get_child(1) as Label
            _reserve(screen_button,SCREEN_BUTTON.grow(4.0))
            touch_menu_plain.append(screen_button)
        var light_rect := Rect2(23,364,91,32)
        light_button = _touch(canvas,"toggle_lights","СВЕТ",light_rect.position,light_rect.size)
        light_button_label = light_button.get_child(1) as Label
        _reserve(light_button,light_rect.grow(4.0))
        var fog_rect := Rect2(124,364,91,32)
        fog_button = _touch(canvas,"toggle_fog","ПТФ",fog_rect.position,fog_rect.size)
        fog_button_label = fog_button.get_child(1) as Label
        _reserve(fog_button,fog_rect.grow(4.0))
        tilt_button = _touch(canvas,"toggle_tilt","НАКЛОН",TILT_BUTTON.position,TILT_BUTTON.size)
        tilt_button_label = tilt_button.get_child(1) as Label
        _reserve(tilt_button,TILT_BUTTON.grow(4.0))
        assist_button = _touch(canvas,"cycle_assist","ЭКСПЕДИЦИЯ",ASSIST_BUTTON.position,ASSIST_BUTTON.size)
        assist_button_label = assist_button.get_child(1) as Label
        _reserve(assist_button,ASSIST_BUTTON.grow(4.0))
        graphics_button = _touch(canvas,"graphics_menu","ГРАФИКА",GRAPHICS_BUTTON.position,GRAPHICS_BUTTON.size)
        _reserve(graphics_button,GRAPHICS_BUTTON.grow(4.0))
        garage_button = _touch(canvas,"garage_swap","СМЕНА",GARAGE_BUTTON.position,GARAGE_BUTTON.size)
        garage_button.hide()
        trailer_button = _touch(canvas,"trailer_hitch","СЦЕПКА",TRAILER_BUTTON.position,TRAILER_BUTTON.size)
        trailer_label = trailer_button.get_child(1) as Label
        trailer_button.hide()
        _reserve(trailer_button,TRAILER_BUTTON.grow(5.0))
    var gearbox_button := _touch(canvas,"toggle_transmission","АВТО",SHIFT_MODE_BUTTON.position,SHIFT_MODE_BUTTON.size)
    gear_mode_label = gearbox_button.get_child(1) as Label
    _reserve(gearbox_button,SHIFT_MODE_BUTTON.grow(6.0))
    gear_minus_button = _touch(canvas,"gear_down","−",SHIFT_DOWN_BUTTON.position,SHIFT_DOWN_BUTTON.size)
    gear_plus_button = _touch(canvas,"gear_up","+",SHIFT_UP_BUTTON.position,SHIFT_UP_BUTTON.size)
    gear_minus_button.hide()
    gear_plus_button.hide()
    flight_button = _touch(canvas,"toggle_flight","ПОЛЁТ",FLIGHT_BUTTON.position,FLIGHT_BUTTON.size)
    flight_button_label = flight_button.get_child(1) as Label
    flight_up_button = _touch(canvas,"flight_up","ВЫШЕ",FLIGHT_UP_BUTTON.position,FLIGHT_UP_BUTTON.size)
    flight_down_button = _touch(canvas,"flight_down","НИЖЕ",FLIGHT_DOWN_BUTTON.position,FLIGHT_DOWN_BUTTON.size)
    flight_cut_button = _touch(canvas,"flight_cut_engines","ВЫКЛ.\nДВИГ.",FLIGHT_CUT_BUTTON.position,FLIGHT_CUT_BUTTON.size)
    flight_cut_button.hide()
    flight_up_button.hide()
    flight_down_button.hide()
    if touch_ui:
        # Nothing but the five driving buttons, ☰ and the situational ones is on screen until ☰ is pressed.
        for hidden_at_start in [taxi_button,flight_button,gearbox_button,graphics_button]:
            hidden_at_start.hide()
        for plain in touch_menu_plain:
            plain.hide()
    finish_panel = _panel(canvas,Vector2(255,131),Vector2(450,263),Color(0.053,0.113,0.107,0.96))
    finish_text = _label("",Vector2(0,18),22)
    finish_text.size = Vector2(450,228)
    finish_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    finish_panel.add_child(finish_text)
    finish_panel.hide()
    map_popup = _panel(canvas,Vector2(211,82),Vector2(539,398),Color(0.04,0.10,0.095,0.98))
    map_title = _label("",Vector2(17,9),19)
    map_title.modulate = Color("#e6bc7e")
    map_popup.add_child(map_title)
    expanded_map = FreeMap.new()
    expanded_map.position = Vector2(15,41)
    expanded_map.size = Vector2(509,312)
    expanded_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
    map_popup.add_child(expanded_map)
    expanded_map.setup(world_bounds,_course_paths(),_course_places(),route_line,true)
    expanded_map.discovered = found_places
    journal = LogbookPage.new()
    journal.position = expanded_map.position
    journal.size = expanded_map.size
    journal.mouse_filter = Control.MOUSE_FILTER_IGNORE
    map_popup.add_child(journal)
    routes_page = BusPage.new()
    routes_page.position = expanded_map.position
    routes_page.size = expanded_map.size
    routes_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
    map_popup.add_child(routes_page)
    map_legend = _label("",Vector2(18,352),12)
    map_popup.add_child(map_legend)
    map_discovery = _label(_places_text(),Vector2(18,375),14)
    map_discovery.modulate = Color("#d8c299")
    map_popup.add_child(map_discovery)
    _show_map(false)

func _course_bounds() -> Rect2:
    var scr: Script = course.get_script()
    var constants := scr.get_script_constant_map()
    return constants.get("WORLD_BOUNDS",world_bounds)

func _course_paths() -> Array:
    return course.map_paths() if course.has_method("map_paths") else []

func _course_places() -> Array:
    return course.all_places() if course.has_method("all_places") else []

func _nearest_place() -> String:
    if not is_instance_valid(car):
        return "Свободный маршрут"
    var nearest := "Свободный маршрут"
    var best_d2 := 190.0*190.0
    var pos := Vector2(car.position.x,car.position.z)
    for place: Dictionary in _course_places():
        var ds := pos.distance_squared_to(Vector2(place["x"],place["z"]))
        if ds < best_d2:
            best_d2 = ds
            nearest = "%s   ·   %d м" % [place["name"],roundi(sqrt(ds))]
    return nearest

func _loop(name: String) -> AudioStreamPlayer:
    var play := AudioStreamPlayer.new()
    var wave: AudioStreamWAV = load("res://audio/" + name + ".wav")
    wave = wave.duplicate()
    wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
    wave.loop_end = roundi(wave.get_length()*wave.mix_rate)
    play.stream = wave
    play.volume_db = -45.0
    add_child(play)
    play.play()
    return play

func _make_audio() -> void:
    for kind: String in ["boxer","diesel"]:
        var loops: Array[String] = []
        for mode_name: String in ["load","coast"]:
            for band in BoxerAudio.BANDS.size():
                loops.append("%s_%s_%d" % [kind,mode_name,band])
        loops.append(kind+"_limiter")
        motor_streams[kind] = _layered(loops)
    motor_sound = AudioStreamPlayer.new()
    motor_sound.name = "MotorSound"
    motor_sound.volume_db = -80.0
    motor_sound.bus = _engine_bus()
    add_child(motor_sound)
    exhaust_pops = _shots("ExhaustPops","boxer_pop",-7.0)
    exhaust_crackle = _shots("ExhaustCrackle","boxer_crackle",-11.0)
    _fit_motor_voice()
    flight_sound = AudioStreamPlayer.new()
    flight_sound.name = "FlightSound"
    flight_sound.stream = _layered(["cyber_core","cyber_turbine","cyber_thrust"])
    flight_sound.volume_db = -80.0
    add_child(flight_sound)
    flight_sound.play()
    flight_cue = AudioStreamPlayer.new()
    flight_cue.name = "FlightCue"
    add_child(flight_cue)
    road_sound = _loop("tire_texture")
    road_sound.volume_db = -80.0
    signal_sound = AudioStreamPlayer.new()
    signal_sound.volume_db = -11.0
    add_child(signal_sound)

## Loops that share one clock and one pitch; the mix is set per layer.
func _layered(names: Array[String]) -> AudioStreamSynchronized:
    var stack := AudioStreamSynchronized.new()
    stack.stream_count = names.size()
    for i in names.size():
        var wave: AudioStreamWAV = load("res://audio/" + names[i] + ".wav")
        wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
        wave.loop_end = roundi(wave.get_length()*wave.mix_rate)
        stack.set_sync_stream(i,wave)
        stack.set_sync_stream_volume(i,-80.0)
    return stack

## One-shots picked at random, never the same twice in a row, with a little spread in pitch and force.
func _shots(title: String, file: String, volume: float) -> AudioStreamPlayer:
    var pool := AudioStreamRandomizer.new()
    for i in 5:
        pool.add_stream(-1,load("res://audio/%s_%d.wav" % [file,i]))
    pool.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
    pool.random_pitch = 1.14
    pool.random_volume_offset_db = 2.0
    var play := AudioStreamPlayer.new()
    play.name = title
    play.stream = pool
    play.bus = _engine_bus()
    play.max_polyphony = 4
    play.volume_db = volume
    add_child(play)
    return play

func _engine_bus() -> StringName:
    if AudioServer.get_bus_index("Engine") < 0:
        AudioServer.add_bus()
        var index := AudioServer.bus_count-1
        AudioServer.set_bus_name(index,"Engine")
        AudioServer.add_bus_effect(index,AudioEffectEQ6.new())
        var ceiling := AudioEffectHardLimiter.new() # overlapping bangs must not clip
        ceiling.ceiling_db = -2.5
        AudioServer.add_bus_effect(index,ceiling)
    return &"Engine"

## Gives the engine the character of the current vehicle: colour trim or 8×8 body.
func _fit_motor_voice() -> void:
    var profile := BoxerAudio.profile_for(car.eight_by_eight_variant,garage.active_id if is_instance_valid(garage) else 0)
    var stack: AudioStreamSynchronized = motor_streams[profile.kind]
    if boxer_voice.profile == profile and motor_sound.stream == stack:
        return
    boxer_voice.profile = profile
    if motor_sound.stream != stack:
        motor_sound.stream = stack
        motor_sound.play()
    var eq: AudioEffectEQ6 = AudioServer.get_bus_effect(AudioServer.get_bus_index("Engine"),0)
    for band in 6:
        eq.set_band_gain_db(band,profile.eq[band])

## One-shot turbine cues follow the flight state, not the keys that caused it.
func _update_flight_cue() -> void:
    var phase := "ground"
    if flight.active:
        phase = "cut" if flight.engine_cut else ("flare" if flight.drop_flare else "powered")
    if phase == flight_phase:
        return
    var cue := ""
    if phase == "cut" or phase == "ground":
        cue = "cyber_stop"
    elif phase == "flare":
        cue = "cyber_relight"
    elif flight_phase == "ground":
        cue = "cyber_start"
    flight_phase = phase
    if cue != "" and audio_on:
        flight_cue.stream = load("res://audio/"+cue+".wav")
        flight_cue.pitch_scale = 0.84 if car.eight_by_eight_variant >= 0 else 1.0
        flight_cue.volume_db = -11.0 if phase == "ground" else -5.0
        flight_cue.play()

func _update_audio(dt: float) -> void:
    if motor_sound == null:
        return
    _fit_motor_voice()
    _update_flight_cue()
    if not audio_on:
        flight_cue.stop()
        exhaust_pops.stop()
        exhaust_crackle.stop()
    var airborne := flight.active
    flight_audio_mix = lerpf(flight_audio_mix, 1.0 if airborne else 0.0, 1.0-exp(-(34.0 if airborne else 23.0)*dt))
    var ground_mix := 1.0-flight_audio_mix if audio_on else 0.0
    var rpm := car.idle_rpm if airborne else car.motor_rpm
    var pull := car.throttle_amount
    if car.eight_by_eight_variant >= 0 and car.current_gear != 0 and not airborne:
        var travel := absf(car.local_velocity.z)/(9.4 if car.current_gear > 0 else 4.0)
        var effort := (car.motor_rpm-car.idle_rpm)/(car.max_rpm-car.idle_rpm)
        rpm = lerpf(car.idle_rpm,car.max_rpm,boxer_voice.crawl(dt,effort,clampf(travel,0.0,1.0)))
        pull = boxer_voice.crawl_load(pull,car.steering_amount)
    boxer_voice.advance(dt, rpm, car.max_rpm, 0.0 if airborne else car.throttle_input,
        0.0 if airborne else pull, not airborne and car.motor_is_redline)
    motor_sound.pitch_scale = boxer_voice.pitch
    motor_sound.volume_db = linear_to_db(maxf(boxer_voice.level*ground_mix,0.0001))
    var motor_layers: AudioStreamSynchronized = motor_sound.stream
    for i in BoxerAudio.LAYERS:
        motor_layers.set_sync_stream_volume(i,linear_to_db(maxf(boxer_voice.gains[i],0.0001)))
    if airborne or not audio_on:
        boxer_voice.hush()
    elif boxer_voice.pop_due == BoxerAudio.BANG:
        exhaust_pops.play()
    elif boxer_voice.pop_due == BoxerAudio.CRACKLE:
        exhaust_crackle.play()

    # Rotor pitch follows flight motion; on a ballistic drop power goes to
    # zero independently of the unpowered van's increasing fall speed.
    var travel := Vector2(flight.velocity.x,flight.velocity.z).length() if airborne else 0.0
    var rising := maxf(flight.velocity.y,0.0) if airborne else 0.0
    var effort := maxf(clampf(travel/24.0,0.0,1.0)*0.68,clampf(rising/7.4,0.0,1.0))
    if flight.drop_flare:
        effort = maxf(effort,0.82)
    # Eight engines under an 8×8 hum lower and thicker than the four of the van.
    var heavy := car.eight_by_eight_variant >= 0
    flight_sound.pitch_scale = lerpf(flight_sound.pitch_scale,(0.83+0.46*effort)*(0.86 if heavy else 1.0),1.0-exp(-7.0*dt))
    flight_effort = lerpf(flight_effort,effort,1.0-exp(-5.0*dt))
    var flight_layers: AudioStreamSynchronized = flight_sound.stream
    flight_layers.set_sync_stream_volume(0,linear_to_db(lerpf(0.95,0.75,flight_effort)*(1.2 if heavy else 1.0)))
    flight_layers.set_sync_stream_volume(1,linear_to_db(lerpf(0.20,0.62,flight_effort)))
    flight_layers.set_sync_stream_volume(2,linear_to_db(lerpf(0.16,0.85,flight_effort)))
    var jet_gain := lerpf(0.32,0.40,effort)*flight_audio_mix*flight.engine_power if audio_on else 0.0
    flight_sound.volume_db = linear_to_db(maxf(jet_gain,0.0001))

    # Let the engine carry speed. A fixed-pitch, low texture is audible only
    # when actual wheels roll on rough ground, never on asphalt or in flight.
    var road_gain := 0.0
    if not airborne and audio_on:
        var planar_speed := Vector2(car.linear_velocity.x,car.linear_velocity.z).length()
        if planar_speed > 0.7:
            road_gain = 0.034*smoothstep(0.7,11.0,planar_speed)*_road_roughness()*ground_mix
    var next_db := linear_to_db(maxf(road_gain,0.0001))
    var rate := 13.0 if next_db > road_sound.volume_db else 22.0
    road_sound.volume_db = lerpf(road_sound.volume_db,next_db,1.0-exp(-rate*dt)) if audio_on else -80.0

func _road_roughness() -> float:
    var roughness := 0.0
    for wheel: Wheel in car.wheel_array:
        if not is_instance_valid(wheel.last_collider) or not wheel.is_colliding() or wheel.spring_force <= 28.0:
            continue
        var p := wheel.last_collision_point
        if wheel.last_collision_normal.y <= 0.44 or course.town_asphalt(p.x,p.z):
            continue
        match wheel.surface_type:
            "Dirt", "Gravel":
                roughness += 1.0
            "Rock":
                roughness += 0.68
            "WetClay":
                roughness += 0.47
            "Grass":
                roughness += 0.30
    return roughness/float(maxi(1,car.wheel_array.size()))

func _play_signal(kind: String) -> void:
    if not audio_on or signal_sound == null:
        return
    signal_sound.stream = load("res://audio/" + kind + ".wav")
    signal_sound.play()

func _notification(what: int) -> void:
    if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_WM_CLOSE_REQUEST,NOTIFICATION_WM_GO_BACK_REQUEST,NOTIFICATION_APPLICATION_FOCUS_OUT]:
        logbook.flush()
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
        _cancel_orbit_pointer()
        _let_go(HELD+BRAKE_KEYS)

## Build version in the corner on phones, so a report names the installed APK. In the layer of the rest: after each
## layer the engine cuts the work of the graphics chip, and a weak phone pays 4 ms to take the whole screen up again.
func _make_version_label() -> void:
    var version := _label("Игра %s" % ProjectSettings.get_setting("application/config/version","?"),Vector2(12,65),12)
    version.name = "VersionLabel"
    hud_layer.add_child(version) # the last: over everything

func _label(words: String, at: Vector2, fontsize: int) -> Label:
    var l := Label.new()
    l.text = words
    l.position = at
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.add_theme_font_size_override("font_size",fontsize)
    l.add_theme_color_override("font_shadow_color",Color("#192228"))
    l.add_theme_constant_override("shadow_offset_x",1)
    l.add_theme_constant_override("shadow_offset_y",2)
    # The outline of a shadow has its own glyph texture and costs every label a second draw call.
    l.add_theme_constant_override("shadow_outline_size",0)
    return l

func _take_web_update() -> void:
    logbook.flush()
    JavaScriptBridge.pwa_update()

func _reserve(button: TouchScreenButton, rect: Rect2) -> void:
    camera_reserved.append(rect)
    camera_reserved_owner.append(button)

func _set_touch_menu(open: bool) -> void:
    touch_menu_open = open and touch_ui
    if is_instance_valid(menu_label):
        menu_label.text = "✕" if touch_menu_open else "☰"

## `translucent` marks the translucent driving buttons: faint at rest, clearly lit while a finger is on them.
func _touch(layer: CanvasLayer, action: String, words: String, at: Vector2, s: Vector2, translucent := false) -> TouchScreenButton:
    var b := TouchScreenButton.new()
    b.name = "Touch_" + action.replace(" ","_")
    b.action = action
    b.position = at
    var shape := RectangleShape2D.new()
    shape.size = s
    # Button shapes are centered on their local origin; use a child visual and
    # place the button at the rectangle center in viewport units.
    b.shape_centered = true
    b.shape = shape
    b.position = at + s * 0.5
    b.visibility_mode = TouchScreenButton.VISIBILITY_ALWAYS
    b.visible = touch_ui
    layer.add_child(b)
    # Under the whole HUD, so that the fills are one draw call and the words that follow them merge too.
    var p := ColorRect.new()
    p.position = -s*0.5
    p.size = s
    p.color = Color(0.07,0.12,0.14,0.73)
    p.mouse_filter = Control.MOUSE_FILTER_IGNORE
    p.z_index = -1
    b.add_child(p)
    var l := _label(words,-s/2,14 if s.x<65 else 16)
    l.size = s
    l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    b.add_child(l)
    if translucent:
        var dim := func() -> void:
            p.color.a = TOUCH_FILL_REST
            l.modulate.a = TOUCH_LABEL_REST
        dim.call()
        b.pressed.connect(func() -> void:
            p.color.a = TOUCH_FILL_PRESSED
            l.modulate.a = 1.0)
        b.released.connect(dim)
    return b
