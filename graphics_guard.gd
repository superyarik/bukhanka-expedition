extends Node
## Steps «Авто» down when a PC is too slow for it: once in a run, and for that run only. lab.gd puts it into the
## game where it may act at all (`wanted`). It measures the real time between two frames, as `delta` is cut when a
## frame has more steps of the physics than are allowed. While the player's own choice is in force, or the window is
## not in front, its _process is off.
const GraphicsSwitch = preload("res://graphics_switch.gd")
const GraphicsProfile = preload("res://graphics_profile.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const Rehearsal = preload("res://graphics_rehearsal.gd")
const WARM_UP := 15000000 # microseconds in which the game was really drawn: new places and shaders come then
const LOOK := 10000000    # of the frames that one answer is made from
const BAD_LOOKS := 2      # in a row: the shaders of a first night or another program spoil one, a slow PC all of them
const LONGEST := 250000   # a longer frame counts as this one
const BIN := 250          # the frames are counted by their length in such steps: nothing to sort, no array that grows
const SLOWEST_HZ := 20.0  # no screen is slower: the system does not know (0 or -1, and Windows may say 1)
const WORDS := "Графика: Экономный, чтобы было плавно"

var _graphics: GraphicsSwitch
var _notify: Callable # takes a text
var _focused := false
var _asked := false
var _last := 0   # when the last frame was, 0 when the next one begins a new look
var _drawn := 0  # Engine.get_frames_drawn() then
var _warm := 0
var _bins := PackedInt32Array()
var _count := 0
var _span := 0
var _bad := 0    # looks in a row
var _hz := 0.0   # of the screen of the last look

## Not on a phone, nor in a browser, nor when somebody measures or tests the game or has named the graphics.
static func wanted(engine_args := OS.get_cmdline_args(), args := OS.get_cmdline_user_args(), other_device := MobileQuality.wanted() or OS.has_feature("web")) -> bool:
    return not other_device and "--script" not in engine_args and "-s" not in engine_args and "--mobile-quality" not in args \
        and not Array(args).any(func(arg: String) -> bool: return arg.begins_with("--gfx-profile="))

func setup(graphics: GraphicsSwitch, notify: Callable) -> void:
    _graphics = graphics
    _notify = notify
    _bins.resize(LONGEST/BIN+1)
    _hz = _screen_hz()
    _focused = DisplayServer.window_is_focused()
    graphics.settled.connect(_on_settled)
    _watch()

func _watch() -> void:
    _last = 0
    set_process(_focused and not _asked and _graphics.choice == &"auto" and not _graphics.slow)

func _notification(what: int) -> void:
    match what:
        NOTIFICATION_WM_WINDOW_FOCUS_IN,NOTIFICATION_WM_WINDOW_FOCUS_OUT:
            _focused = what == NOTIFICATION_WM_WINDOW_FOCUS_IN
            _watch()
        NOTIFICATION_PAUSED,NOTIFICATION_UNPAUSED:
            _last = 0

func _process(_dt: float) -> void:
    take(Time.get_ticks_usec(),Engine.get_frames_drawn())

## One frame. One that was not drawn (a hidden or a minimised window) and the first after a break begin a new look, and
## the bad ones are counted anew.
## A long one does not: one load among hundreds of frames does not move the p95, and a computer that has nothing but
## such frames needs help most.
func take(now: int, drawn: int) -> void:
    var gap := mini(now-_last,LONGEST)
    var whole := _last != 0 and drawn != _drawn
    _last = now
    _drawn = drawn
    if not whole:
        _bad = 0
        _begin()
    elif _warm < WARM_UP:
        _warm += gap
    else:
        _bins[gap/BIN] += 1
        _count += 1
        _span += gap
        if _span >= LOOK:
            _judge()

func _begin() -> void:
    if _count > 0:
        _bins.fill(0)
        _count = 0
        _span = 0

func _judge() -> void:
    var hz := _screen_hz()
    var p95 := at_60_hz(_rank(0.95),hz,Engine.max_fps)
    var beside := Rehearsal.latest > _last-_span and Rehearsal.latest <= _last # the hidden night made frames longer
    _begin()
    var fitting := GraphicsProfile.guard(p95,_graphics.profile.id)
    if hz != _hz or beside or fitting == _graphics.profile.id or _graphics.busy: # another rate: the window has changed its screen
        _hz = hz
        _bad = 0
        return
    _bad += 1
    if _bad < BAD_LOOKS:
        return
    _asked = true
    _graphics.slow = true
    _watch()
    _graphics.request(fitting,false)

## So long are `share` of the frames at most, in ms.
func _rank(share: float) -> float:
    var left := ceili(share*_count)
    for i in _bins.size():
        left -= _bins[i]
        if left <= 0:
            return (i+0.5)*BIN/1000.0
    return LONGEST/1000.0

## On a screen or with a cap slower than 60 Hz every frame is long while the computer waits. So its time counts for
## what it would be at 60 Hz: the 33 ms of a screen of 30 Hz are 17, and only frames that miss their turn are more.
static func at_60_hz(ms: float, hz: float, cap: int) -> float:
    if hz < SLOWEST_HZ:
        hz = 60.0
    return ms*minf((minf(hz,cap) if cap > 0 else hz)/60.0,1.0)

func _screen_hz() -> float:
    return DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())

## Of its own switch, with the words for the player, or of another one. A choice that the player has made meanwhile
## needs no words.
func _on_settled(choice: StringName, error: Error) -> void:
    _watch()
    if _asked and error != OK:
        push_warning("GraphicsGuard: no step down, «%s» failed: %s" % [choice,error_string(error)])
    if _asked and _graphics.choice == &"auto" and _graphics.profile.id == &"mobile":
        _notify.call(WORDS)
    if _asked:
        _graphics.settled.disconnect(_on_settled)
