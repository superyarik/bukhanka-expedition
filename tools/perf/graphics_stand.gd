extends Node
## Measuring stand: puts the van at the control views of graphics_views.json and records frame
## intervals, draw calls and memory, or saves pictures. On a PC graphics_route.gd creates it;
## in a phone build made by phone.sh it is the main scene and reads graphics_options.json.
## Every result is a line "GFX_ROW,<csv>"; the run ends with "GFX_DONE".

const VIEWS_PATH := "res://tools/perf/graphics_views.json"
const OPTIONS_PATH := "res://tools/perf/graphics_options.json"
const HEADER := "version,sha,device,os,renderer,resolution,profile,scene,run,frames,p50_ms,p95_ms,p99_ms,over_33_pct,over_50_pct,draw_calls_p95,primitives_p95,memory_mb,first_drive_ms,notes,max_ms,build_world_ms,battery_c,mean_ms"
const CAMERAS := {"chase":0,"far":1,"hood":2,"orbit":3,"driver":4,"cabin_rear":5}
const LOG_PIECE := 120 # intervals in one log line: logcat cuts a line at 1 KB, "123.45 " takes 7 bytes
const PARTS := ["all","scale_0.5","no_hud","no_shadow","no_scripts","nothing_drawn","all"]
const SETTLE_FRAMES := 20 # a settle lasts at least this many frames: a first-use hitch is one long frame

var lab: Node3D
var options := {}
var rows := PackedStringArray([HEADER])
var mode := "quick"
var out := ""
var build_world_ms := 0
var first_drive_ms := 0
var invalid := 0
var held: Array[Array] = [] # [body, where it came to rest]
var sway := {} # a view that drives: speed, half of its way, where it is now
var spent := PackedFloat64Array([0,0,0,0]) # microseconds: scripts of the physics, the engine's physics, scripts of the frame, the rest
var steps := 0 # of the physics, in the same time
var lap := [3,0] # which of the four runs now, since when
var ride := {} # mode `ride`: the road, how far along it, how long it has been stuck, how often it was put back

## One of these runs before every other node and one after them: between them are the scripts.
class Clock extends Node:
    var turn: Callable
    var last := false
    func _init(stand_turn: Callable, is_last: bool) -> void:
        turn = stand_turn
        last = is_last
        process_priority = 10000 if last else -10000
        process_physics_priority = process_priority
    func _physics_process(_dt: float) -> void:
        turn.call(1 if last else 0)
    func _process(_dt: float) -> void:
        turn.call(3 if last else 2)

func _turn(next: int) -> void:
    var now := Time.get_ticks_usec()
    spent[lap[0]] += now-lap[1]
    steps += int(next==0)
    lap = [next,now]

func _ready() -> void:
    for last: bool in [false,true]:
        add_child(Clock.new(_turn,last))
    # Only as the main scene of a phone build: on a PC the route calls run() itself.
    if get_tree().current_scene == self:
        var file: Variant = JSON.parse_string(FileAccess.get_file_as_string(OPTIONS_PATH))
        run.call_deferred(file if file is Dictionary else {})

func run(run_options: Dictionary) -> void:
    options = run_options
    mode = options.get("mode","quick")
    out = options.get("out","")
    if mode not in ["capture","quick","full","still","cold","ride","parts"]:
        _fail("unknown mode "+mode)
        return
    if mode=="capture" and out.is_empty():
        _fail("capture needs --gfx-out")
        return
    if not out.is_empty():
        DirAccess.make_dir_recursive_absolute(out)
    var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VIEWS_PATH))
    var wanted: String = options.get("views","all")
    var views: Array = data.views.filter(func(v: Dictionary) -> bool: return wanted=="all" or v.id in wanted.split(","))
    # A view of what an older world has not got yet is left out there.
    views = views.filter(func(v: Dictionary) -> bool: return not v.has("needs") or ResourceLoader.exists(v.needs))
    for id in wanted.split(","):
        if id.begins_with("R") and id.substr(1).is_valid_int():
            views.append({"id":id,"route":id.to_int(),"camera":"chase"})
    if views.is_empty():
        _fail("no such view: "+wanted)
        return
    if not OS.has_feature("mobile"):
        # A covered window stops drawing and freezes the counters.
        DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP,true)
        if options.has("background"): # pictures and counts, no timing: the window leaves the keyboard to others
            DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
        else:
            DisplayServer.window_move_to_foreground()
    var start := Time.get_ticks_msec()
    lab = load("res://lab.tscn").instantiate()
    get_tree().root.add_child(lab)
    build_world_ms = Time.get_ticks_msec()-start
    await RenderingServer.frame_post_draw
    # From 0.40 the first frames draw the shader warm-up under the splash: the game starts after it.
    var warmup: Variant = lab.get("warmup")
    if warmup != null and warmup.running:
        await warmup.finished
        await RenderingServer.frame_post_draw
    first_drive_ms = Time.get_ticks_msec()
    print("GFX_INFO,build_world_ms=%d,first_drive_ms=%d" % [build_world_ms,first_drive_ms])
    print("GFX_HEADER,"+HEADER)
    await _choose(StringName(str(options.get("profile",""))))
    if mode!="cold": # which shows a first start as it is
        await _rehearsed()
    if mode=="cold":
        await _cold()
    elif mode=="ride":
        await _ride()
    else:
        await _secs(8.0 if OS.has_feature("mobile") else 3.0)
        if mode=="parts": # first the heat of a drive: a phone lowers its clocks after a minute or two
            await _place(views[0])
            await _secs(maxf(str(options.get("settle","")).to_float(),0.0))
        for view: Dictionary in views:
            await _place(view)
            match mode:
                "capture": await _capture(view.id)
                "quick": await _quick(view.id)
                "still": await _still(view.id)
                "parts": await _parts(view.id)
                "full": await _full(view.id,view.id in data.long)
    if mode!="capture" and not out.is_empty():
        var csv := FileAccess.open(out.path_join(mode+".csv"),FileAccess.WRITE)
        csv.store_string("\n".join(rows)+"\n")
        csv.close()
    if OS.has_feature("mobile"):
        await _secs(1.5) # phone.sh reads the frames of the last window while the game still draws
    print("GFX_DONE,rows=%d,invalid=%d" % [rows.size()-1,invalid])
    get_tree().quit(1 if invalid>0 else 0)

## A view holds still for the whole measurement: without this the van rolls down a slope.
## The vehicle solver keeps running, so its price stays in the frame.
func _physics_process(dt: float) -> void:
    if not ride.is_empty():
        _steer(dt)
    for pair in held:
        var body: RigidBody3D = pair[0]
        body.global_transform = pair[1]
        body.linear_velocity = Vector3.ZERO
        body.angular_velocity = Vector3.ZERO
    if not sway.is_empty():
        # To and fro along its heading at one speed, always at the same height over the ground.
        var body: RigidBody3D = held[0][0]
        var rest: Transform3D = held[0][1]
        sway.at += sway.speed*sway.way*dt
        if absf(sway.at)>sway.half:
            sway.way = -signf(sway.at)
        var place := rest.origin-rest.basis.z*float(sway.at)
        place.y = rest.origin.y-float(sway.ground)+_ground_y(place.x,place.z)
        body.global_position = place
        body.linear_velocity = -rest.basis.z*float(sway.speed)*float(sway.way)

func _fail(reason: String) -> void:
    print("GFX_ERROR,"+reason)
    get_tree().quit(2)

func _frames(n: int) -> void:
    for i in n:
        await get_tree().process_frame

func _ticks(n: int) -> void:
    for i in n:
        await get_tree().physics_frame

func _secs(s: float, least_frames := 0) -> void:
    var start := Time.get_ticks_usec()
    var frame := 0
    while Time.get_ticks_usec()-start < s*1e6 or frame < least_frames:
        await get_tree().process_frame
        frame += 1

func _ground_y(x: float, z: float) -> float:
    var query := PhysicsRayQueryParameters3D.create(Vector3(x,300,z),Vector3(x,-100,z))
    query.exclude = [lab.car.get_rid()]
    var hit := lab.get_world_3d().direct_space_state.intersect_ray(query)
    return hit.position.y if hit else 0.0

func _weather(night: bool, snow: bool) -> void:
    if lab.day_night.enabled != night:
        lab.day_night.toggle()
    lab.day_night.blend = 1.0 if night else 0.0
    if lab.winter.enabled != snow:
        lab.winter.toggle()
    # The game lays the snow over 20 s; the stand takes the finished winter at once.
    lab.winter.cover = 1.0 if snow else 0.0
    lab.winter.haze = lab.winter.cover

## The paint and the kit of the ordinary van, taken over from the garage that shows them (0 is the start van).
func _trim(wanted: int) -> void:
    if lab.garage.active_id != wanted:
        lab.garage.swap_at(lab.garage.slots.find(wanted))

## Sets the whole state of a view, so that the views do not depend on their order.
func _place(view: Dictionary) -> void:
    if view.has("route"): # R540 stands 540 m along the first bus route, where `ride` passes
        var road := _road(1)
        var at := road.sample_baked(float(view.route))
        var way := road.sample_baked(fposmod(float(view.route)+4.0,road.get_baked_length()))-at
        view.merge({"x":at.x,"z":at.y,"yaw":rad_to_deg(atan2(-way.x,-way.y))})
    held.clear()
    sway.clear()
    Input.action_release("Throttle")
    await _ticks(1)
    var variant := int(view.get("variant",-1))
    lab._set_eight_variant(variant)
    _trim(int(view.get("trim",0)))
    _weather(view.get("night",false),view.get("winter",false))
    var yaw := deg_to_rad(float(view.yaw))
    var y: float = view.y if view.has("y") else _ground_y(view.x,view.z)+(0.9 if variant<0 else 1.0)
    lab._teleport(Vector3(view.x,y,view.z),yaw)
    for trailer: RigidBody3D in lab.trailer_rig.trailers:
        lab.trailer_rig.park_home(trailer)
    lab.grime.set_grime(float(view.get("grime",0.0)))
    lab.camera_mode = CAMERAS[view.camera]
    lab.cabin_look = Vector2.ZERO
    if view.camera=="orbit":
        lab.orbit_yaw = deg_to_rad(float(view.orbit[0]))
        lab.orbit_pitch = deg_to_rad(float(view.orbit[1]))
        lab.orbit_distance = view.orbit[2]
        lab.orbit_visual_yaw = lab.orbit_yaw
        lab.orbit_visual_pitch = lab.orbit_pitch
        lab.orbit_visual_distance = lab.orbit_distance
    if view.has("trailer"):
        var trailer: RigidBody3D = lab.trailer_rig.trailers[int(view.trailer)]
        var turned := Basis(Vector3.UP,yaw+PI)
        var at: Vector3 = lab.trailer_rig.ball()-turned*(lab.trailer_rig.tongue(trailer)-trailer.global_position)*trailer.global_basis
        trailer.global_transform = Transform3D(turned,at)
        PhysicsServer3D.body_set_state(trailer.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,trailer.global_transform)
        lab.trailer_rig._connect_hitch(trailer)
    if view.has("climb_ticks"):
        await _ticks(10)
        lab.flight.start()
        await _ticks(60)
        Input.action_press("flight_up")
        await _ticks(int(view.climb_ticks))
        Input.action_release("flight_up")
    lab.expires = 0.0
    await _secs(1.5,SETTLE_FRAMES)
    if not view.has("climb_ticks"): # the hover holds itself
        held.append([lab.car,lab.car.global_transform])
        if lab.trailer_rig.attached != null:
            held.append([lab.trailer_rig.attached,lab.trailer_rig.attached.global_transform])
    if view.has("sway"): # [m/s, metres to each side]
        var at: Vector3 = lab.car.global_position
        sway = {"speed":float(view.sway[0]),"half":float(view.sway[1]),"at":0.0,"way":1.0,"ground":_ground_y(at.x,at.z)}
    if view.get("gas",false): # the wheels spin, the van stays where it is held
        Input.action_press("Throttle")

func _device() -> String:
    return OS.get_model_name() if OS.has_feature("mobile") else OS.get_processor_name()

static func _clean(text: String) -> String:
    return text.replace(",",";").replace("\n"," ")

static func _rank(sorted: PackedFloat32Array, share: float) -> float:
    return sorted[maxi(ceili(share*sorted.size())-1,0)]

## Frame intervals in ms, draw calls and primitives of every frame of `span` seconds.
func _sample(span: float, over := Callable()) -> Dictionary:
    var gaps := PackedFloat32Array()
    var calls := PackedFloat32Array()
    var prims := PackedFloat32Array()
    var caps := PackedInt32Array() # Engine.max_fps of every frame: the game may move it
    var drawn := Engine.get_frames_drawn()
    var start := Time.get_ticks_usec()
    var last := start
    var states: Array[Dictionary] = []
    spent.fill(0.0)
    steps = 0
    while last-start < span*1e6 and not (over.is_valid() and over.call()):
        await get_tree().process_frame
        var now := Time.get_ticks_usec()
        gaps.append((now-last)/1000.0)
        last = now
        if mode in ["cold","ride"]:
            states.append(_state())
            if states.size()>3:
                states.pop_front()
            if gaps[-1]>(200.0 if mode=="cold" else 60.0):
                _print_long(gaps.size(),gaps[-1],states)
        calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
        prims.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
        caps.append(Engine.max_fps)
    return {"gaps":gaps,"calls":calls,"prims":prims,"caps":caps,"drawn":Engine.get_frames_drawn()-drawn,
        "cpu":"cpu=%s;steps=%.1f" % ["/".join(Array(spent).map(func(us: float) -> String: return "%.1f" % (us/1000.0/gaps.size()))),float(steps)/gaps.size()]}

## What a cold start may draw for the first time.
func _state() -> Dictionary:
    return {"drops":lab.wet_fx.total_water,"clods":lab.wet_fx.total_mud,"mud":lab.mud_fx.total_spawned,"foam":lab.wet_fx.foam_count,
        "grass":lab.grass_tracks.segment_count,"ruts":lab.winter.tracks.segment_count,
        "smoke":lab.drift_smoke.puffs.filter(func(puff: CPUParticles3D) -> bool: return puff.emitting).size(),
        "snow":int(lab.winter.snow.visible),"night":int(lab.day_night.enabled)}

## A long frame: where the van was and what appeared in the two frames before it.
func _print_long(frame: int, gap: float, states: Array[Dictionary]) -> void:
    var at: Vector3 = lab.car.global_position
    print("GFX_LONG,frame=%d,ms=%.0f,at=%.1f %.1f %.1f,before=%s,then=%s,now=%s" % [frame,gap,at.x,at.y,at.z,
        str(states[0]).replace(",",""),str(states[-2] if states.size()>1 else {}).replace(",",""),str(states[-1]).replace(",","")])

## A PC draws the night beforehand, for 6-11 s after the start and after other graphics (graphics_rehearsal.gd): nothing is
## measured beside it.
func _rehearsed() -> void:
    await _frames(3) # it begins after the next picture
    var start := Time.get_ticks_msec()
    while get_tree().root.has_node("Rehearsal") and Time.get_ticks_msec()-start<60000:
        await get_tree().process_frame
    print("GFX_INFO,rehearsal_ms=%d%s" % [Time.get_ticks_msec()-start,",still running" if get_tree().root.has_node("Rehearsal") else ""])

## Other graphics than the game started with, for this run only, as a player would choose them: the frames of the
## switch are a row of their own. A game that cannot switch, or that runs them already, stays as it is.
func _choose(wanted: StringName) -> void:
    if wanted.is_empty() or _profile()==wanted:
        return
    if lab.get("graphics")==null:
        _fail("this game cannot change its graphics")
        return
    await _secs(8.0 if OS.has_feature("mobile") else 3.0)
    await _rehearsed()
    lab.graphics.request(wanted,false)
    var sample := await _sample(20.0,func() -> bool: return not lab.graphics.busy)
    _row("switch",1,sample,"to="+str(wanted))
    _print_gaps("switch",1,sample.gaps)
    if _profile()!=str(wanted):
        _fail("still %s, not %s" % [_profile(),wanted])

## The graphics profile the game really runs; a commit from before the profiles only knows of phones.
func _profile() -> String:
    if lab.get("graphics")!=null:
        return str(lab.graphics.profile.id)
    if load("res://mobile_quality.gd").wanted():
        return "mobile"
    return str(lab._graphics_profile().id) if lab.has_method("_graphics_profile") else "desktop"

## A sample between two marks in the log: phone.sh takes the frames shown between them.
func _window(scene: String, number: int, span: float) -> Dictionary:
    print("GFX_WINDOW,%s,%d,begin" % [scene,number])
    var sample := await _sample(span)
    print("GFX_WINDOW,%s,%d,end" % [scene,number])
    return sample

## One CSV row from the frames of a sample, or from its first `limit` seconds.
func _row(scene: String, number: int, sample: Dictionary, note: String, limit := 0.0) -> void:
    var gaps: PackedFloat32Array = sample.gaps
    var count := gaps.size()
    if limit > 0.0:
        var total := 0.0
        for i in gaps.size():
            total += gaps[i]
            if total >= limit*1000.0:
                count = i+1
                break
    var used := gaps.slice(0,count)
    var calls: PackedFloat32Array = sample.calls.slice(0,count)
    var prims: PackedFloat32Array = sample.prims.slice(0,count)
    used.sort()
    calls.sort()
    prims.sort()
    var over33 := 0
    var over50 := 0
    var sum := 0.0
    for i in count:
        sum += gaps[i]
        over33 += int(gaps[i]>33.3)
        over50 += int(gaps[i]>50.0)
    var notes := PackedStringArray([note] if not note.is_empty() else [])
    if mode=="cold":
        # The stall sum: the time that the long frames took beyond a usual frame of this event.
        var stall := 0.0
        for i in count:
            if gaps[i]>100.0:
                stall += gaps[i]-_rank(used,0.5)
        notes.append("stall_ms=%.0f" % stall)
    if sample.drawn < sample.gaps.size()*0.9:
        notes.append("INVALID drawn=%d/%d" % [sample.drawn,sample.gaps.size()])
        invalid += 1
    var caps: PackedInt32Array = sample.get("caps",PackedInt32Array()).slice(0,count)
    if not caps.is_empty():
        caps.sort()
        notes.append("max_fps=%d" % caps[0] if caps[0]==caps[-1] else "max_fps=%d..%d" % [caps[0],caps[-1]])
    if sample.has("cpu"): # ms a frame of the processor: see `spent`
        notes.append(sample.cpu)
    notes.append("tex_mb=%.1f" % (Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)/1048576.0))
    notes.append("nodes=%d" % Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
    if options.has("stand"):
        notes.append("stand="+str(options.stand))
    # The game reads --gfx-disable itself; here it only labels the rows.
    if options.has("disable"):
        notes.append("disable="+str(options.disable).replace(",","+"))
    var viewport := get_viewport()
    var size := DisplayServer.window_get_size()
    var row := PackedStringArray([ProjectSettings.get_setting("application/config/version"),
        str(options.get("sha","")),_clean(_device()),_clean(OS.get_name()+" "+OS.get_version()),
        _clean(RenderingServer.get_video_adapter_name()+" "+RenderingServer.get_video_adapter_api_version()),
        "%dx%d@%.2f" % [size.x,size.y,viewport.scaling_3d_scale],
        _profile(),
        scene,str(number),str(count),
        "%.2f" % _rank(used,0.5),"%.2f" % _rank(used,0.95),"%.2f" % _rank(used,0.99),
        "%.1f" % (over33*100.0/count),"%.1f" % (over50*100.0/count),
        "%d" % _rank(calls,0.95),"%d" % _rank(prims,0.95),
        "%.1f" % (Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.0),
        str(first_drive_ms),_clean(";".join(notes)),"%.1f" % used[-1],str(build_world_ms),"","%.2f" % (sum/count)]) # battery_c is filled by phone.sh
    rows.append(",".join(row))
    print("GFX_ROW,"+rows[-1])

## The raw intervals of a point, in pieces that fit a logcat line (about 1 KB); kept beside the CSV.
func _print_gaps(scene: String, number: int, gaps: PackedFloat32Array) -> void:
    var piece := PackedStringArray()
    for i in gaps.size():
        piece.append("%.2f" % gaps[i])
        if piece.size()==LOG_PIECE or i==gaps.size()-1:
            print("GFX_GAPS,%s,%d,%s" % [scene,number," ".join(piece)])
            piece.clear()

func _point(scene: String, settle: float, span: float, number: int, note := "") -> void:
    await _secs(settle,SETTLE_FRAMES if settle>0.0 else 0)
    var sample := await _window(scene,number,span)
    _row(scene,number,sample,note)
    _print_gaps(scene,number,sample.gaps)
    # The limit of every frame, only when the game moved it during the sample.
    var caps: PackedInt32Array = sample.caps
    if Array(caps).any(func(cap: int) -> bool: return cap!=caps[0]):
        for at in range(0,caps.size(),LOG_PIECE):
            print("GFX_CAPS,%s,%d,%s" % [scene,number," ".join(Array(caps.slice(at,at+LOG_PIECE)).map(str))])

## Every view once. With the `limits` option (a probe) every view is measured once per frame limit,
## all in one start of the game: the run number is the place of the limit in the list.
func _quick(scene: String) -> void:
    var limits: PackedStringArray = str(options.get("limits","")).split(",",false)
    if limits.is_empty():
        # `settle` gives the view more time before the look, `span` a longer look.
        var span := str(options.get("span","")).to_float()
        await _point(scene,str(options.get("settle","")).to_float(),span if span>0.0 else 3.0,1)
        return
    var before := Engine.max_fps
    for i in limits.size():
        Engine.max_fps = int(limits[i])
        await _point(scene,2.0,3.0,i+1,"limit="+limits[i])
    Engine.max_fps = before

## Three repeats: 60 s after 15 s of warm-up on the long views (with the first 20 s of each
## as a second row), 10 s on the others.
func _full(scene: String, long: bool) -> void:
    await _secs(13.5 if long else 0.5)
    for number in [1,2,3]:
        var sample := await _window(scene,number,60.0 if long else 10.0)
        _row(scene,number,sample,"window=%d" % (60 if long else 10))
        if long:
            _row(scene,number,sample,"window=20",20.0)
        _print_gaps(scene,number,sample.gaps)

## The world is paused and the frame rate has no limit: the price of drawing alone.
func _still(scene: String) -> void:
    var limit := Engine.max_fps
    var vsync := DisplayServer.window_get_vsync_mode()
    lab.process_mode = Node.PROCESS_MODE_DISABLED
    Engine.max_fps = 0
    DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
    await _point(scene,0.5,3.0,1,"still")
    DisplayServer.window_set_vsync_mode(vsync)
    Engine.max_fps = limit
    lab.process_mode = Node.PROCESS_MODE_INHERIT

## What a frame is spent on: one part after the other is left out, in one process and at one heat. The first look and
## the last are the whole picture: what differs between them is the phone. The option `parts` gives another list: words
## of _leave_out(), several at once with a plus.
func _parts(scene: String) -> void:
    var limit := Engine.max_fps
    Engine.max_fps = 0
    var list: PackedStringArray = str(options.get("parts","")).split(",",false)
    var number := 0
    for part: String in list if not list.is_empty() else PARTS:
        number += 1
        var back: Array[Callable] = []
        for word in part.split("+"):
            back.append_array(_leave_out(word))
        await _point(scene,1.0,5.0,number,part)
        back.reverse()
        for undo in back:
            undo.call()
    Engine.max_fps = limit

## Takes one thing out of the picture, or makes it cheaper, and returns what puts it back.
func _leave_out(word: String) -> Array[Callable]:
    var view := get_viewport()
    var sun: DirectionalLight3D = lab.find_children("*","DirectionalLight3D",true,false)[0]
    var env: Environment = (lab.find_children("*","WorldEnvironment",true,false)[0] as WorldEnvironment).environment
    var value := word.get_slice("_",1)
    match word.get_slice("_",0):
        "lod":
            return [_swap(view,&"mesh_lod_threshold",value.to_float())]
        "scale":
            return [_swap(view,&"scaling_3d_scale",value.to_float())]
        "no":
            match value:
                "hud":
                    var layers := lab.find_children("*","CanvasLayer",true,false).filter(func(layer: CanvasLayer) -> bool: return layer.visible)
                    var back: Array[Callable] = []
                    for layer: CanvasLayer in layers:
                        back.append(_swap(layer,&"visible",false))
                    return back
                "shadow": return [_swap(sun,&"shadow_enabled",false)]
                "scripts": return [_swap(lab,&"process_mode",Node.PROCESS_MODE_DISABLED)]
                "fog": # the ground of a phone lays it over itself since 0.46
                    var again := func() -> void:
                        if lab.ground_visuals.has_method("set_fog"):
                            lab.ground_visuals.set_fog(env)
                    var fog := _swap(env,&"fog_enabled",false)
                    again.call()
                    return [again,fog] # put back from the last to the first
                "reflection": return [_swap(env,&"reflected_light_source",Environment.REFLECTION_SOURCE_DISABLED)]
        "nothing": return [_swap(view,&"disable_3d",true)]
        "text:twice": # two lines of a phone's HUD are another word first, in each frame, as up to 0.45
            var twice := func() -> void:
                lab.camera_help.text = "Свайп — обзор   ·   щипок — зум"
                lab.hint.text = lab._nearest_place()
            get_tree().process_frame.connect(twice)
            return [get_tree().process_frame.disconnect.bind(twice)]
        "casters": return [_swap(sun,&"shadow_caster_mask",value.to_int())]
        "reach": return [_swap(sun,&"directional_shadow_max_distance",value.to_float())]
        "splits": return [_swap(sun,&"directional_shadow_mode",value.to_int()-1)] # 1 or 2
        "atlas":
            RenderingServer.directional_shadow_atlas_set_size(value.to_int(),true)
            return [RenderingServer.directional_shadow_atlas_set_size.bind(2048,true)]
        "filter":
            RenderingServer.directional_soft_shadow_filter_set_quality(value.to_int() as RenderingServer.ShadowQuality)
            return [RenderingServer.directional_soft_shadow_filter_set_quality.bind(load("res://mobile_quality.gd").SHADOW_FILTER)]
    # hide:Name leaves out a branch of the scene, flat:Name only its shadow.
    if word.begins_with("hide:") or word.begins_with("flat:"):
        var back: Array[Callable] = []
        for node in lab.find_children(word.get_slice(":",1),"",true,false):
            if word.begins_with("hide:"):
                # lab.gd shows some of its HUD again every frame: nothing drawn is as good as hidden.
                back.append(_swap(node,&"modulate",Color.TRANSPARENT) if node is CanvasItem else _swap(node,&"visible",false))
                continue
            for part: GeometryInstance3D in node.find_children("*","GeometryInstance3D",true,false)+([node] if node is GeometryInstance3D else []):
                back.append(_swap(part,&"cast_shadow",GeometryInstance3D.SHADOW_CASTING_SETTING_OFF))
        if not back.is_empty():
            return back
    if word!="all":
        _fail("no such part: "+word)
    return []

static func _swap(what: Object, property: StringName, value: Variant) -> Callable:
    var was: Variant = what.get(property)
    what.set(property,value)
    return func() -> void: what.set(property,was)

## Drives a bus route round and round with the pedals and the wheel, a row for every `span` seconds (60), `minutes` in
## all (15). A van that is stuck or has left the road is put back on it; the rows count that.
func _ride() -> void:
    var span := maxf(str(options.get("span","")).to_float(),0.0)
    span = span if span>0.0 else 60.0
    var minutes := str(options.get("minutes","")).to_float()
    var road := _road(int(str(options.get("route","1"))))
    _weather(false,false)
    lab.camera_mode = CAMERAS.chase
    lab.set_mode(2,false)
    var cap := str(options.get("cap","0")).split("@") # a frame limit for a probe, "30@3" from the third minute on
    ride = {"road":road,"at":0.0,"slow":0.0,"back":0}
    _back_on_road()
    for number in ceili((minutes if minutes>0.0 else 15.0)*60.0/span):
        var from := [ride.at,ride.back]
        if int(cap[0])>0 and number*span>=(cap[1].to_float()*60.0 if cap.size()>1 else 0.0):
            Engine.max_fps = int(cap[0])
        var sample := await _window("ride",number+1,span)
        _row("ride",number+1,sample,"metres=%.0f;put_back=%d;ram_mb=%.0f" % [fposmod(ride.at-from[0],road.get_baked_length()),ride.back-from[1],OS.get_static_memory_usage()/1048576.0])
        _print_gaps("ride",number+1,sample.gaps)
    ride.clear()
    for action: String in ["Throttle","Brakes","Steer Left","Steer Right"]:
        Input.action_release(action)

func _road(route: int) -> Curve2D:
    var road := Curve2D.new()
    for point: Vector2 in load("res://bus_routes.gd").line(route,lab.course):
        road.add_point(point)
    return road

func _back_on_road() -> void:
    var at: Vector2 = ride.road.sample_baked(ride.at)
    var way: Vector2 = (ride.road.sample_baked(fposmod(ride.at+4.0,ride.road.get_baked_length()))-at).normalized()
    lab._teleport(Vector3(at.x,_ground_y(at.x,at.y)+0.9,at.y),atan2(-way.x,-way.y))
    ride.slow = -3.0

func _steer(dt: float) -> void:
    var road: Curve2D = ride.road
    var whole := road.get_baked_length()
    var place := Vector2(lab.car.global_position.x,lab.car.global_position.z)
    var nose := -Vector2(lab.car.global_basis.z.x,lab.car.global_basis.z.z).normalized()
    var speed: float = lab.car.linear_velocity.length()
    # The nearest place only a little ahead: where the road crosses itself the whole of it has two.
    var best := INF
    var from: float = ride.at
    for i in 13:
        var d := place.distance_to(road.sample_baked(fposmod(from+i*0.5,whole)))
        if d<best:
            best = d
            ride.at = fposmod(from+i*0.5,whole)
    var guide := road.sample_baked(fposmod(ride.at+5.0+speed*0.6,whole))-place
    var turn := nose.angle_to(guide) # right is positive: z looks down on the map
    var wheel := clampf(atan(5.0*sin(turn)/maxf(guide.length(),1.0))/0.6,-1.0,1.0)
    Input.action_release("Steer Left" if wheel>0.0 else "Steer Right")
    Input.action_press("Steer Right" if wheel>0.0 else "Steer Left",absf(wheel))
    var bend := absf(nose.angle_to(road.sample_baked(fposmod(ride.at+16.0,whole))-road.sample_baked(fposmod(ride.at+12.0,whole))))
    var goal := lerpf(8.5,4.0,clampf(bend/0.8,0.0,1.0))
    if speed>goal+1.0:
        Input.action_release("Throttle")
        Input.action_press("Brakes",0.35)
    else:
        Input.action_release("Brakes")
        Input.action_press("Throttle",clampf((goal-speed)*0.4+0.3,0.0,1.0))
    ride.slow = ride.slow+dt if speed<0.6 or best>9.0 else minf(ride.slow,0.0)
    if ride.slow>5.0:
        ride.back += 1
        ride.at = fposmod(ride.at+15.0,whole) # past what has stopped it
        _back_on_road()

## The first seconds of a new process: start, first drive, first night, first winter, first tracks in
## grass and snow, first water and wet clay, first tyre smoke, first drive of a snowy night.
func _cold() -> void:
    held.clear()
    await _point("start",0.0,5.0,1)
    Input.action_press("Throttle")
    await _point("first_drive",0.0,5.0,1)
    Input.action_release("Throttle")
    lab.reset_vehicle()
    await _secs(2.0)
    lab.day_night.toggle()
    await _point("first_night",0.0,5.0,1)
    lab.day_night.toggle()
    await _secs(3.0)
    lab.winter.toggle()
    await _point("first_winter",0.0,6.0,1)
    lab.winter.toggle()
    await _secs(4.0) # the snow melts in about a second
    await _first_tracks("first_grass_tracks",false)
    await _first_tracks("first_snow_tracks",true)
    await _first_ford()
    await _first_smoke()
    await _first_tracks("first_winter_night",true,true)

## Puts the van at rest on the ground and lets it settle: what the place itself brings is drawn
## before the measurement starts.
func _park(x: float, z: float, yaw: float) -> void:
    lab._teleport(Vector3(x,_ground_y(x,z)+0.64,z),yaw)
    await _secs(5.0,SETTLE_FRAMES)

## Drives over a meadow, so that the wheels leave their first ribbons: in the grass, then in the snow.
func _first_tracks(scene: String, snow: bool, night := false) -> void:
    _weather(night,snow)
    await _park(-18.0,-18.0,PI)
    var tracks: Node = lab.winter.tracks if snow else lab.grass_tracks
    var before: int = tracks.segment_count
    lab.set_mode(2,false)
    Input.action_press("Throttle")
    print("GFX_WINDOW,%s,1,begin" % scene)
    var sample := await _sample(6.0,func() -> bool: return lab.car.global_position.z>18.0)
    print("GFX_WINDOW,%s,1,end" % scene)
    Input.action_release("Throttle")
    _row(scene,1,sample,"segments=%d" % (tracks.segment_count-before))
    _print_gaps(scene,1,sample.gaps)
    if snow:
        _weather(false,false)
        await _secs(4.0)

## Drives through the ford from its dry bank, then into the wet clay: drops, foam and clods.
func _first_ford() -> void:
    var drops: int = lab.wet_fx.total_water
    var clods: int = lab.wet_fx.total_mud
    var foam := [0]
    var sample := {"gaps":PackedFloat32Array(),"calls":PackedFloat32Array(),"prims":PackedFloat32Array(),"drawn":0}
    for leg: Array in [[468.0,51.5,72.0],[228.0,-216.0,-193.0]]: # x, z of the start, z of the end
        await _park(leg[0],leg[1],PI)
        lab.set_mode(2,false)
        Input.action_press("Throttle")
        print("GFX_WINDOW,first_ford,1,begin")
        var part := await _sample(9.0,func() -> bool:
            foam[0] = maxi(foam[0],lab.wet_fx.foam_count)
            return lab.car.global_position.z>leg[2])
        print("GFX_WINDOW,first_ford,1,end")
        Input.action_release("Throttle")
        for key: String in ["gaps","calls","prims"]:
            var all: PackedFloat32Array = sample[key]
            all.append_array(part[key])
            sample[key] = all
        sample.drawn += part.drawn
    _row("first_ford",1,sample,"drops=%d;clods=%d;foam=%d" % [lab.wet_fx.total_water-drops,lab.wet_fx.total_mud-clods,foam[0]])
    _print_gaps("first_ford",1,sample.gaps)

## A powerslide on the drift pad, timed in physics ticks as tests/drift.gd drives it.
func _first_smoke() -> void:
    await _park(290.0,164.0,PI)
    var smoking := [0,Engine.get_physics_frames()]
    var steps := [[64,"Handbrake",1.0],[93,"Handbrake",0.0],[112,"Steer Left",0.0],[128,"Steer Right",0.45],[235,"Steer Right",0.0]]
    lab.car.linear_velocity = Vector3(0,0,7.0)
    Input.action_press("Throttle")
    Input.action_press("Steer Left",0.64)
    print("GFX_WINDOW,first_smoke,1,begin")
    var sample := await _sample(12.0,func() -> bool:
        var tick: int = Engine.get_physics_frames()-smoking[1]
        while not steps.is_empty() and tick>=steps[0][0]:
            if steps[0][2]>0.0:
                Input.action_press(steps[0][1],steps[0][2])
            else:
                Input.action_release(steps[0][1])
            steps.pop_front()
        smoking[0] += int(lab.drift_smoke.puffs.any(func(puff: CPUParticles3D) -> bool: return puff.emitting))
        return tick>=365)
    print("GFX_WINDOW,first_smoke,1,end")
    for action: String in ["Throttle","Steer Left","Steer Right","Handbrake"]:
        Input.action_release(action)
    _row("first_smoke",1,sample,"smoke_frames=%d" % smoking[0])
    _print_gaps("first_smoke",1,sample.gaps)

## A picture with the HUD and one without it.
func _capture(scene: String) -> void:
    if not sway.is_empty() or Input.is_action_pressed("Throttle"):
        await _secs(2.0) # foam, waves and dust need a while to grow
    await _snap(scene)
    lab.set_process(false) # it shows the minimap again every frame
    var layers := lab.find_children("*","CanvasLayer",true,false).filter(func(layer: CanvasLayer) -> bool: return layer.visible)
    for layer: CanvasLayer in layers:
        layer.hide()
    await _snap(scene+"_nohud")
    for layer: CanvasLayer in layers:
        layer.show()
    lab.set_process(true)

func _snap(file: String) -> void:
    await _frames(2)
    await RenderingServer.frame_post_draw
    var image := get_viewport().get_texture().get_image()
    var probe := image.duplicate() as Image
    probe.resize(16,9)
    var blank := probe.get_data().count(probe.get_data()[0])==probe.get_data().size()
    if blank or image.save_png(out.path_join(file+".png"))!=OK:
        print("GFX_ERROR,no picture for "+file)
        invalid += 1
    else:
        print("GFX_PNG,"+file)
