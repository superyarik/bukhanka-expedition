extends Control
## The menu «Графика»: one node that lab.gd makes at its first opening and lays over the HUD. It draws itself when
## something changes and hears events only while it is open: then every new touch and the keys of a choice are its
## own. What is picked is asked for with «Применить», and the menu closes itself when that is in place.
const GraphicsSwitch = preload("res://graphics_switch.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const CHOICES := GraphicsSwitch.Settings.CHOICES
const NAMES := {&"auto":"Авто",&"mobile":"Экономный",&"balanced":"Сбалансированный",&"ultra":"Высокий"}
const IN_FORCE := "включено"
const NOW := "  ·  сейчас: "
const LATER := "  ·  будет: "
const LATER_SHADOWS := "Тени полностью сменятся после перезапуска игры"
const PANEL := Rect2(211,82,539,398) # of the map
const ROWS := Rect2(226,123,509,61)  # the first row
const ROW_STEP := 67.0
const CANCEL := Rect2(226,418,250,48)
const APPLY := Rect2(485,418,250,48)
const NAME_FONT := 17
const NOTE_FONT := 14
const WORDS_FONT := 13
const ROOM := 445.0 # for the words of a row
const AMBER := Color("#e6bc7e")
const TEXT := Color("#e8e2d0")
const DIM := Color("#a6b8ac")
const PAPER := Color("#263b34")
const LIT := Color("#3a5549")
const INK := Color("#172520")
const NOBODY := -2
const MOUSE := -1

var picked := &"auto"
var graphics: GraphicsSwitch
var _ask: Callable    # takes a choice
var _notify: Callable # takes a text
var _touch := false
var _asked := &""     # with «Применить», until it is in place
var _failed := false
var _finger := NOBODY # the one that the menu follows
var _under := &""     # what it went down on
var _frame := StyleBoxFlat.new()

func setup(switch: GraphicsSwitch, ask: Callable, notify: Callable, touch: bool) -> void:
    graphics = switch
    _ask = ask
    _notify = notify
    _touch = touch
    size = Vector2(960,540)
    mouse_filter = MOUSE_FILTER_IGNORE
    _frame.bg_color = Color(0.04,0.10,0.095,0.98)
    _frame.set_corner_radius_all(10)
    graphics.settled.connect(_on_settled)
    graphics.started.connect(queue_redraw) # also by graphics_guard.gd, while the player reads

func open() -> void:
    picked = graphics.choice if _asked == &"" else _asked
    _failed = false
    _finger = NOBODY
    _under = &""
    get_tree().quit_on_go_back = false # «back» on Android closes the menu first
    set_process_input(true)
    show()
    queue_redraw()

func close() -> void:
    hide()
    set_process_input(false)
    get_tree().set_deferred("quit_on_go_back",true) # after the «back» that may have brought us here

func _notification(what: int) -> void:
    if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible:
        close()

# ---------------------------------------------------------------------------- what it says

## What each choice means on such a device, in the order of the menu. A browser has the trees, the grass and the
## water of a phone with any choice: there the words promise less.
static func notes(handheld: bool, web: bool) -> Array[String]:
    return [
        "Игра выбирает сама",
        "Плавнее всего"+(", меньше греет" if handheld else ", но картинка проще"),
        ("Чётче" if web else "Красивее")+(", но медленнее и сильнее греет" if handheld else ", но медленнее"),
        ("Тени видны дальше" if web else "Гуще трава, дальше тени")+(". Ещё медленнее и горячее" if handheld else ". Нужен быстрый компьютер")]

func note(index: int) -> String:
    var words := notes(MobileQuality.wanted(),OS.has_feature("web"))[index]
    if index > 0:
        return words
    if graphics.choice == &"auto":
        return words+NOW+NAMES[graphics.profile.id]
    return words+LATER+NAMES[graphics.meant(&"auto").id]

## The line over the buttons.
func words() -> String:
    if graphics.busy:
        return "Меняю графику…"
    if _failed:
        return "Не получилось. Графика осталась прежней"
    if graphics.waits(picked):
        return LATER_SHADOWS
    return "" if _touch else "↑ ↓ — выбор   ·   Enter — применить   ·   Esc — отмена"

func row(index: int) -> Rect2:
    return Rect2(ROWS.position+Vector2(0,ROW_STEP*index),ROWS.size)

func _draw() -> void:
    draw_rect(Rect2(Vector2.ZERO,size),Color(0.02,0.05,0.05,0.45)) # nothing behind it answers now
    draw_style_box(_frame,PANEL)
    _say("ГРАФИКА",PANEL.position+Vector2(17,29),19,AMBER)
    for i in CHOICES.size():
        var box := row(i)
        var chosen := CHOICES[i] == picked
        draw_rect(box,LIT if chosen or _under == CHOICES[i] else PAPER)
        var dot := box.position+Vector2(24,box.size.y*0.5)
        draw_arc(dot,8.0,0,TAU,24,AMBER if chosen else DIM,1.8,true)
        if chosen:
            draw_rect(box,AMBER,false,1.5)
            draw_circle(dot,4.6,AMBER)
        _say(NAMES[CHOICES[i]],box.position+Vector2(48,26),NAME_FONT,TEXT)
        _say(note(i),box.position+Vector2(48,47),NOTE_FONT,DIM)
        if CHOICES[i] == graphics.choice:
            _say(IN_FORCE,box.position+Vector2(48+ROOM-_width(IN_FORCE,NOTE_FONT),26),NOTE_FONT,AMBER)
    _say(words(),Vector2(ROWS.position.x+3,408),WORDS_FONT,AMBER if graphics.busy or _failed else DIM)
    _button(CANCEL,&"cancel","Закрыть" if graphics.busy else "Отмена",LIT,TEXT)
    _button(APPLY,&"apply","Применить",PAPER if graphics.busy else AMBER,DIM if graphics.busy else INK)

func _button(box: Rect2, id: StringName, word: String, fill: Color, ink: Color) -> void:
    draw_rect(box,fill.lightened(0.2) if _under == id else fill)
    _say(word,box.position+Vector2((box.size.x-_width(word,NAME_FONT))*0.5,30),NAME_FONT,ink)

func _width(text: String, font_size: int) -> float:
    return ThemeDB.fallback_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x

func _say(text: String, at: Vector2, font_size: int, color: Color) -> void:
    draw_string(ThemeDB.fallback_font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,color)

# ---------------------------------------------------------------------------- what it hears

## The last of the HUD in the tree, so it hears everything first. A finger that was down before goes on to the
## button it holds when it is lifted: otherwise that button would stay pressed for good.
func _input(event: InputEvent) -> void:
    if event is InputEventKey:
        if not _key(event):
            return
    elif event is InputEventScreenTouch:
        if not _pointer(event.index,event.position,event.pressed,event.canceled):
            return
    elif event is InputEventMouseButton:
        # The mouse that the system makes of a finger is taken away too, but the finger has done its work.
        if event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT:
            _pointer(MOUSE,event.position,event.pressed,event.canceled)
        if not event.pressed:
            return
    else:
        return
    get_viewport().set_input_as_handled()

## The repeats of a held key do nothing: W may still be down from driving when the menu opens.
func _key(event: InputEventKey) -> bool:
    var hit := event.pressed and not event.echo
    var step := int(event.is_action("drive_backward"))-int(event.is_action("Throttle"))
    if step != 0:
        if hit:
            _pick(CHOICES[clampi(CHOICES.find(picked)+step,0,CHOICES.size()-1)])
    elif event.physical_keycode in [KEY_ENTER,KEY_KP_ENTER]:
        if hit:
            _apply()
    elif event.physical_keycode == KEY_ESCAPE:
        if hit:
            close()
    else:
        return false
    return true

## Something happens when the finger is lifted where it went down, but not when the system takes it away, as Android
## does for its own gestures.
func _pointer(finger: int, at: Vector2, down: bool, canceled: bool) -> bool:
    if down:
        _finger = finger
        _under = _what(at)
        queue_redraw()
        return true
    if finger != _finger:
        return false
    var what := _under if not canceled and _what(at) == _under else &""
    _finger = NOBODY
    _under = &""
    queue_redraw()
    match what:
        &"apply": _apply()
        &"cancel",&"beside": close()
        &"auto",&"mobile",&"balanced",&"ultra": _pick(what)
    return true

func _what(at: Vector2) -> StringName:
    if not graphics.busy:
        for i in CHOICES.size():
            if row(i).has_point(at):
                return CHOICES[i]
        if APPLY.has_point(at):
            return &"apply"
    if CANCEL.has_point(at):
        return &"cancel"
    return &"panel" if PANEL.has_point(at) else &"beside"

func _pick(choice: StringName) -> void:
    if graphics.busy:
        return
    picked = choice
    _failed = false
    queue_redraw()

func _apply() -> void:
    if graphics.busy:
        return
    _failed = false
    _asked = picked
    _ask.call(picked) # may be in place at once
    queue_redraw()

func _on_settled(_choice: StringName, error: Error) -> void:
    var mine := _asked != &""
    _asked = &""
    _failed = mine and error != OK
    if visible and mine and error == OK:
        close()
    elif visible:
        queue_redraw()
    elif _failed:
        _notify.call("Не получилось. Графика осталась прежней")
