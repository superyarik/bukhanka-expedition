extends "res://tests/bus.gd"
## The page «МАРШРУТЫ» of the logbook: the third press of the map key opens it, the fourth closes the panel. Four
## routes, their records, the totals; a logbook changed by hand stays within its limits; no row is wider than the page.
const Logbook = preload("res://logbook.gd")
const SIZE := Vector2(509,312)
const ROAD := {1:"6 остановок  ·  1,2 км",2:"9 остановок  ·  2,5 км",3:"6 остановок  ·  1,4 км",4:"3 остановки  ·  0,5 км"}
const TITLES := {1:"Западное кольцо",2:"Кольцевая",3:"Горное кольцо",4:"Через брод"}
const VANS := {1:"Олива",2:"Серая",3:"Экспедиция",4:"Mint"}
var Page: GDScript
var page: Control

func _probe() -> void:
    if ResourceLoader.exists("res://bus_page.gd"):
        Page = load("res://bus_page.gd")
    if Page==null:
        check(false,"the page of the routes exists")
        quit(1)
        return
    _fitting()
    if not start_game():
        return
    page = game.routes_page
    await seconds(0.5)
    car.freeze = true
    await _keys()
    await _records_shown()
    await _lap_shown()
    game.free()
    await _by_hand()
    print("BUS PAGE failures=",failures)
    quit(int(failures!=0))

func texts() -> Array:
    return page.lines.map(func(line: Dictionary) -> String: return line.text)

func lit(route: int) -> int:
    return page.stars.filter(func(star: Dictionary) -> bool: return star.route==route and star.lit).size()

func room(words: String, font_size: int) -> float:
    return ThemeDB.fallback_font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x

func _fitting() -> void:
    check(Page.fit("Просека",200.0,12)==["Просека",12],"a short row keeps its size")
    var long := "Лесной кордон → Просека → Западный хутор"
    var smaller: Array = Page.fit(long,room(long,11)+0.5,13)
    check(smaller==[long,11],"a long one is printed smaller (%s)" % [smaller])
    var cut: Array = Page.fit(long,120.0,13)
    check(cut[1]==Page.MIN_FONT and Page.MIN_FONT==10 and cut[0].ends_with("…") and long.begins_with(cut[0].trim_suffix("…").strip_edges()) and room(cut[0],10)<=120.0,"a longer one ends with an ellipsis, not smaller than 10 (%s)" % [cut])

func _keys() -> void:
    var key := "КАРТА ещё раз — " if game.touch_ui else "K — "
    check(Rect2(Vector2.ZERO,game.map_popup.size).encloses(Rect2(page.position,page.size)) and page.size==SIZE and not page.visible,"the page has its place in the panel and starts hidden")
    var seen := []
    for step in 4:
        await press("full_map")
        seen.append([game.map_popup.visible,game.expanded_map.is_visible_in_tree(),game.journal.is_visible_in_tree(),page.is_visible_in_tree()])
        if step==1:
            check(game.map_title.text=="БОРТЖУРНАЛ" and game.map_legend.text==key+"маршруты","the logbook leads to the routes (%s)" % game.map_legend.text)
        if step==2:
            check(game.map_title.text=="МАРШРУТЫ" and game.map_legend.text==key+"закрыть","the routes say how to close (%s)" % game.map_legend.text)
            check(not game.haul_label.visible and not game._orbit_allowed(),"the page covers the line of a job and holds the camera")
            _empty_page()
    check(seen==[[true,true,false,false],[true,false,true,false],[true,false,false,true],[false,false,false,false]],"map, logbook, routes, closed (%s)" % [seen])
    await press("full_map")
    check(game.expanded_map.visible and game.map_title.text=="КАРТА МЕСТНОСТИ","then the map again")
    game._show_map(false)

## A new player: every route is there, none is done.
func _empty_page() -> void:
    var shown := texts()
    check(shown.slice(0,3)==["МАРШРУТЫ","0 / 12","Перевезено акул  0   ·   Кругов  0"],"the head of an empty page (%s)" % [shown.slice(0,3)])
    for route: int in TITLES:
        var at := 3+(route-1)*5
        check(shown.slice(at,at+4)==[str(route),TITLES[route],VANS[route],"ещё не пройден  ·  "+ROAD[route]],"route %d (%s)" % [route,shown.slice(at,at+4)])
        var names := " → ".join(PackedStringArray(Array(Routes.route(route).stops).map(func(id: String) -> String: return Routes.STOPS[id].name)))
        var row: String = shown[at+4]
        check(row==names or (row.ends_with("…") and names.begins_with(row.trim_suffix("…").strip_edges()) and room(names,10)>SIZE.x-30.0),"route %d names its stops in order (%s)" % [route,row])
        check(lit(route)==0 and page.stars.filter(func(star: Dictionary) -> bool: return star.route==route).size()==3,"route %d has three empty stars" % route)
    check(shown.size()==23,"nothing else is written (%d)" % shown.size())
    check(shown[7]=="Лесной кордон → Просека → Западный хутор → Северный · площадь → Опушка → Южный пруд","all stops of the route 1 fit")
    _inside("an empty page")

## Every row lies on the page and no two of them overlap.
func _inside(label: String) -> void:
    var font := ThemeDB.fallback_font
    var boxes: Array[Rect2] = []
    var small := 0
    for line: Dictionary in page.lines:
        boxes.append(Rect2(line.at-Vector2(0.0,font.get_ascent(line.size)*0.75),Vector2(room(line.text,line.size),font.get_ascent(line.size)*0.75)))
        small += int(line.size<10)
    var first := boxes.size()
    for star: Dictionary in page.stars:
        boxes.append(Rect2(star.at-Vector2(5.6,5.6),Vector2(11.2,11.2)))
    var out := []
    for i in boxes.size():
        if not Rect2(8,8,SIZE.x-16,SIZE.y-16).encloses(boxes[i]):
            out.append(i)
        for j in range(i+1,boxes.size()):
            if boxes[i].intersects(boxes[j]) and not (i>=first and j>=first):
                out.append([i,j])
    check(out.is_empty() and small==0,"%s: every row is on the page, none overlaps, none is smaller than 10 (%s)" % [label,out])

func _records_shown() -> void:
    var book: RefCounted = game.logbook
    for record: Array in [["bus/1/stars",3.0],["bus/1/comfort",96.0],["bus/3/stars",2.0],["bus/3/comfort",71.0]]:
        book.submit(record[0],record[1])
    book.add("bus_sharks",128.0)
    book.add("bus_laps",7.0)
    game._show_map(true,2)
    await ticks(3)
    var shown := texts()
    check(shown.slice(0,3)==["МАРШРУТЫ","5 / 12","Перевезено акул  128   ·   Кругов  7"],"the sum of the stars and the totals (%s)" % [shown.slice(0,3)])
    check(shown[6]=="лучший комфорт 96 %  ·  6 остановок  ·  1,2 км" and shown[16]=="лучший комфорт 71 %  ·  6 остановок  ·  1,4 км","the best comfort (%s, %s)" % [shown[6],shown[16]])
    check(shown[11].begins_with("ещё не пройден") and shown[21].begins_with("ещё не пройден"),"the other two are not done")
    check([1,2,3,4].map(lit)==[3,0,2,0],"the stars of each route (%s)" % [[1,2,3,4].map(lit)])
    _inside("with records")
    var drawn := [0]
    page.draw.connect(func() -> void: drawn[0] += 1)
    await ticks(20)
    check(drawn[0]==0,"an unchanged page is not redrawn")
    book.add("bus_sharks",2.0)
    await ticks(5)
    check(texts()[2]=="Перевезено акул  130   ·   Кругов  7" and drawn[0]==1,"the open page follows the counters")
    game._show_map(false)

## A lap that is really finished gets on the page.
func _lap_shown() -> void:
    for trim: int in [1,3]:
        await take(trim)
    await lap("southbank")
    for id: String in ["northbank","fork","southbank"]:
        await serve(id)
    game._show_map(true,2)
    await ticks(3)
    var comfort := int(game.logbook.record("bus/4/comfort"))
    check(comfort>0 and texts()[21]=="лучший комфорт %d %%  ·  3 остановки  ·  0,5 км" % comfort and lit(4)==int(game.logbook.record("bus/4/stars")) and lit(4)>0,"a finished lap is on the page (%s)" % texts()[21])
    check(texts()[2].ends_with("Кругов  8"),"and in the totals (%s)" % texts()[2])
    game._show_map(false)

## What a player may have typed into the file.
func _by_hand() -> void:
    bus = null
    for i in 2:
        await physics_frame
    await _start_with([["bus/1/stars",9],["bus/1/comfort",80],["bus/2/comfort",250],["bus/2/stars",-4],["bus/3/stars","три"],["bus/3/comfort",-20],["bus/4/stars",2.9],["bus/4/comfort","сто"]],-3,"много")
    check(game.logbook.record("bus/1/stars")==9.0 and game.logbook.count("bus_sharks")==-3.0,"the changed file is read")
    var shown := texts()
    check([1,2,3,4].map(lit)==[3,0,0,2] and page.stars.filter(func(star: Dictionary) -> bool: return star.route>0).size()==12,"0…3 stars a route (%s)" % [[1,2,3,4].map(lit)])
    check(shown.slice(0,3)==["МАРШРУТЫ","5 / 12","Перевезено акул  0   ·   Кругов  0"],"the sum is of what is shown, no total is negative (%s)" % [shown.slice(0,3)])
    check([shown[6],shown[11],shown[16],shown[21]]==["лучший комфорт 80 %  ·  "+ROAD[1],"лучший комфорт 100 %  ·  "+ROAD[2],"ещё не пройден  ·  "+ROAD[3],"лучший комфорт 0 %  ·  "+ROAD[4]],"comfort is within 0…100 (%s)" % [[shown[6],shown[11],shown[16],shown[21]]])
    _inside("a logbook changed by hand")
    page.refresh(game.bus.pages(),123456789,98765432)
    _inside("large totals")
    game.free()
    bus = null
    for i in 2:
        await physics_frame
    await _start_with([["bus/1/stars",NAN],["bus/1/comfort",80],["bus/2/stars",INF],["bus/2/comfort",-INF],["bus/3/stars",2],["bus/3/comfort",NAN],["bus/4/stars",-INF],["bus/4/comfort",INF]],NAN,INF)
    check(is_nan(game.logbook.record("bus/1/stars")) and is_inf(game.logbook.count("bus_laps")),"values that are no numbers are read")
    shown = texts()
    check([1,2,3,4].map(lit)==[0,0,2,0] and shown.slice(0,3)==["МАРШРУТЫ","2 / 12","Перевезено акул  0   ·   Кругов  0"],"they count as nothing (%s, %s)" % [[1,2,3,4].map(lit),shown.slice(0,3)])
    check([shown[6],shown[11],shown[16],shown[21]]==["лучший комфорт 80 %  ·  "+ROAD[1],"ещё не пройден  ·  "+ROAD[2],"лучший комфорт 0 %  ·  "+ROAD[3],"ещё не пройден  ·  "+ROAD[4]],"and in the comfort (%s)" % [[shown[6],shown[11],shown[16],shown[21]]])
    page.refresh(game.bus.pages(),-INF,NAN)
    check(texts()[2]=="Перевезено акул  0   ·   Кругов  0","the totals too (%s)" % texts()[2])

## The game with a logbook like this, the page open.
func _start_with(records: Array, sharks: Variant, laps: Variant) -> void:
    var file := ConfigFile.new()
    for one: Array in records:
        file.set_value("records",one[0],one[1])
    file.set_value("stats","bus_sharks",sharks)
    file.set_value("stats","bus_laps",laps)
    file.save(PATH)
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    bus = game.bus
    page = game.routes_page
    await ticks(30)
    game._show_map(true,2)
    await ticks(3)
