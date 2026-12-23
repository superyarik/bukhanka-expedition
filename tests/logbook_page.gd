extends SceneTree
## The map key cycles closed → map → logbook → routes → closed; the logbook page shows places, counters and sections.
const Logbook = preload("res://logbook.gd")
const SAMPLE := [
    {"title":"ПЕРВЫЙ","stars":7,"of":12,"rows":[["Три звезды",3],["Одна звезда",1],["Ни одной",0],["Строка без звёзд",-1]]},
    {"title":"ВТОРОЙ","stars":0,"of":15,"rows":[]}]
var Page: GDScript
var game: Node3D
var fails := 0
var errors := ScriptErrors.new()

## A script error inside `_draw` does not stop the test, so it is counted here.
class ScriptErrors extends Logger:
    var count := 0
    func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
        count += int(error_type==ERROR_TYPE_SCRIPT)

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, label: String) -> void:
    print(("PASS " if yes else "FAIL ")+label)
    fails += int(not yes)

func ticks(n: int) -> void:
    for frame in n:
        await physics_frame

func press(action: String) -> void:
    Input.action_press(action)
    await ticks(3)
    Input.action_release(action)
    await ticks(4)

## Contents of the best time file; empty when there is none.
func best_file() -> String:
    return FileAccess.get_file_as_string(game.BEST_PATH) if FileAccess.file_exists(game.BEST_PATH) else ""

func closed(label: String) -> void:
    check(not game.map_popup.visible and not game.full_map and game.map_page==0,label)

## The map stays open over these buttons on the phone, so they hide on every page.
func phone_page(page: String) -> void:
    if not game.touch_ui:
        return
    var buttons: Array = [game.light_button,game.fog_button,game.tilt_button,game.assist_button]
    check(buttons.all(func(b: TouchScreenButton) -> bool: return not b.visible),page+": light, fog, tilt and driving mode buttons are hidden")
    check(game.map_legend.text.contains("КАРТА ещё раз"),page+": the legend names the touch button")

func _probe() -> void:
    OS.add_logger(errors)
    if ResourceLoader.exists("res://logbook_page.gd"):
        Page = load("res://logbook_page.gd")
    if Page==null:
        check(false,"the logbook page exists")
        quit(1)
        return
    _rows()
    await _sections()
    await _game()
    check(errors.count==0,"no script errors (%d)" % errors.count)
    print("LOGBOOK PAGE failures=",fails)
    quit(int(fails!=0))

func _rows() -> void:
    check(Page.km(42349.0)=="42,3 км" and Page.km(40.0)=="0,0 км","distances have one digit after a comma")
    var book := Logbook.new()
    check(Page.stat_rows(book)==["Пробег  0,0 км","Налёт  0,0 км","Такси  0","Мойки  0","Картон  0"],"an empty logbook shows zeros")
    for stat: Array in [["ground_m",42349.0],["air_m",3120.0],["taxi",7.0],["washes",3.0],["houses",25.0]]:
        book.add(stat[0],stat[1])
    var rows: Array = Page.stat_rows(book)
    check(rows==["Пробег  42,3 км","Налёт  3,1 км","Такси  7","Мойки  3","Картон  25"],"counters are shown in order (%s)" % [rows])

func _sections() -> void:
    var page: Control = Page.new()
    page.size = Vector2(509,312)
    root.add_child(page)
    var drawn := [0]
    page.draw.connect(func() -> void: drawn[0] += 1)
    await ticks(3)
    var before: int = drawn[0]
    page.refresh(Logbook.new(),[{"id":"a","name":"Место"}],SAMPLE)
    await ticks(3)
    check(page.sections==SAMPLE,"the page keeps the sections")
    check(drawn[0]>before and errors.count==0,"refresh draws the sections without errors")
    page.free()

func _game() -> void:
    for old in ["user://logbook-test.cfg","user://logbook-test.cfg.tmp"]:
        if FileAccess.file_exists(old):
            DirAccess.remove_absolute(old)
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    await ticks(30)
    var sites: Array = game.course.exploration_places()
    var book := Logbook.new()
    book.places["ford"] = true
    var rows: Array = Page.place_rows(book,sites+[{"name":"Без записи"}])
    check(rows.size()==13 and rows.map(func(row: Array) -> String: return row[0])==sites.map(func(site: Dictionary) -> String: return site["name"]),"13 places in the order of the world, only those with an id")
    var found := rows.filter(func(row: Array) -> bool: return row[1])
    check(found.size()==1 and found[0][0]=="Каменный брод","only the ford is found")

    check(Rect2(Vector2.ZERO,game.map_popup.size).encloses(Rect2(game.journal.position,game.journal.size)),"the page lies inside the map panel")
    if game.touch_ui:
        await press("touch_menu")
        check(game.light_button.visible and game.fog_button.visible and game.tilt_button.visible and game.assist_button.visible,"the four buttons are shown before the map opens")
    var drawn := [0]
    game.journal.draw.connect(func() -> void: drawn[0] += 1)
    closed("the panel starts closed")

    await press("full_map")
    check(game.map_popup.visible and game.full_map and game.expanded_map.visible and not game.journal.visible,"first press opens the map")
    check(game.map_title.text=="КАРТА МЕСТНОСТИ","the map has its title")
    check(game.map_legend.text==("КАРТА ещё раз — журнал" if game.touch_ui else "K — журнал")+"   ·   Линия — маршрут 1   ·   Янтарный — цель","the map legend leads to the logbook")
    phone_page("map")
    check(drawn[0]==0,"the hidden page is not drawn")

    await press("full_map")
    check(game.map_popup.visible and game.full_map and game.journal.visible and not game.expanded_map.visible,"second press opens the logbook")
    check(game.map_title.text=="БОРТЖУРНАЛ","the logbook has its title")
    check(game.map_legend.text==("КАРТА ещё раз — маршруты" if game.touch_ui else "K — маршруты"),"the logbook legend leads to the routes")
    check(game.journal.sections.any(func(part: Dictionary) -> bool: return part["title"]=="ИСПЫТАНИЯ"),"the page has the section of the trials")
    phone_page("logbook")
    var before: int = drawn[0]
    await ticks(10)
    check(before>0 and drawn[0]>before,"the open page follows the counters")

    await press("full_map")
    check(game.map_popup.visible and game.full_map and game.map_page==2 and not game.journal.visible and not game.expanded_map.visible,"third press leaves the logbook for the routes")
    phone_page("routes")
    before = drawn[0]
    await ticks(10)
    check(drawn[0]==before,"the logbook under the routes is not redrawn")
    await press("full_map")
    closed("fourth press closes the panel")
    before = drawn[0]
    await ticks(10)
    check(drawn[0]==before,"the closed page is not redrawn")

    game.full_map = true
    await ticks(5)
    check(game.map_page==0 and errors.count==0,"full_map set directly does not break a frame")
    game.full_map = false
    await ticks(2)

    await press("full_map")
    await press("full_map")
    check(game.journal.visible and game.map_page==1,"the logbook is open before the finish")
    # A finish slower than the best time is not a record, so the player's file is not written.
    game.run.elapsed = 10.0
    game.best = 1.0
    var record := best_file()
    game._announce_finish()
    check(best_file()==record and game.best==1.0 and not game.finish_text.text.contains("НОВЫЙ РЕКОРД"),"the finish leaves the best time file alone")
    closed("the finish closes the logbook")
    check(game.finish_panel.visible,"the finish panel is shown")
    game.finish_panel.hide()
    await press("full_map")
    check(game.expanded_map.visible and not game.journal.visible and game.map_title.text=="КАРТА МЕСТНОСТИ","after the finish the key opens the map again")

    game._show_map(false)
    game._open_world()
    game.discovery_cooldown = 0.0
    game._teleport(Vector3(240.0,game.course.sample(240.0,-198.0)+0.7,-198.0),PI)
    await ticks(40)
    check(game.logbook.places.has("mud_wash") and game.message.visible and game.message.text.begins_with("Найдено 1 / 13: Грязевая яма и автомойка  ·  "),"the message starts with the count (%s)" % game.message.text)
    var words: Rect2 = game.message.get_global_rect()
    if game.touch_ui:
        check(words.end.x<=794.0 and game.message.text_overrun_behavior==TextServer.OVERRUN_TRIM_ELLIPSIS,"the message ends left of the menu button (%.0f)" % words.end.x)
    else:
        check(game.message.text_overrun_behavior==TextServer.OVERRUN_NO_TRIMMING,"the message is not cut on the desktop")
