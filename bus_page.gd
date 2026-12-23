extends Control
## Second page of the logbook, «МАРШРУТЫ»: the four bus routes, their vans, records and stops. It knows nothing of
## the game.
## refresh(pages, sharks, laps)  `pages` is SharkBus.pages(): {"number", "title", "van", "stars", "comfort", "metres",
##                               "stops": names in order} for every route. The records come from a file that a player
##                               can edit, so everything is brought within its limits here.
## lines: {"text", "at", "size", "color"} and stars: {"route" (0: the one of the total), "at", "lit"} are what is drawn.
const LogbookPage := preload("res://logbook_page.gd")
const Plate := preload("res://bus_plate.gd")
const AMBER := LogbookPage.AMBER
const TEXT := LogbookPage.TEXT
const DIM := LogbookPage.DIM
const MIN_FONT := LogbookPage.MIN_FONT
const MAX_STARS := 3
const MOST := 999999999.0 # of a total
const LEFT := 10.0
const MARGIN := 8.0 # on the right; the stops of the route 1 need 490 px
const STARS_LEFT := 50.0 # from the right edge of the rows
const BLOCKS := 58.0 # the top of the first route
const BLOCK := 60.0
const PLATE := Vector2(26,17)

var lines: Array[Dictionary] = []
var stars: Array[Dictionary] = []
var _shown := [] # the arguments of the last refresh

func refresh(pages: Array, sharks: float, laps: float) -> void:
    var wanted := [pages,sharks,laps]
    if wanted==_shown:
        return
    _shown = wanted
    lines.clear()
    stars.clear()
    var right := size.x-MARGIN
    var sum := 0
    for page: Dictionary in pages:
        sum += _stars_of(page)
    var total := "%d / %d" % [sum,MAX_STARS*pages.size()]
    var total_x := right-_width(total,13)
    _line("МАРШРУТЫ",Vector2(LEFT,25),total_x-LEFT-22.0,13,AMBER)
    _line(total,Vector2(total_x,25),right-total_x+1.0,13,AMBER)
    stars.append({"route":0,"at":Vector2(total_x-10.0,20.5),"lit":true})
    _line("Перевезено акул  %d   ·   Кругов  %d" % [_whole(sharks,MOST),_whole(laps,MOST)],Vector2(LEFT,45),right-LEFT,13,TEXT)
    for i in pages.size():
        _block(pages[i],BLOCKS+BLOCK*i,right)
    queue_redraw()

## [the words, the size]: too wide words get a smaller font, down to MIN_FONT, and then an ellipsis.
static func fit(words: String, width: float, font_size: int) -> Array:
    while font_size>MIN_FONT and _width(words,font_size)>width:
        font_size -= 1
    if _width(words,font_size)<=width:
        return [words,font_size]
    while not words.is_empty() and _width(words+"…",font_size)>width:
        words = words.left(-1).strip_edges(false,true)
    return [words+"…",font_size]

static func _width(words: String, font_size: int) -> float:
    return ThemeDB.fallback_font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x

static func _stars_of(page: Dictionary) -> int:
    return _whole(page.stars,MAX_STARS)

## Within 0…most; 0 for what is no finite number.
static func _whole(value: float, most: float) -> int:
    return int(clampf(value,0.0,most)) if is_finite(value) else 0

func _block(page: Dictionary, top: float, right: float) -> void:
    var earned := _stars_of(page)
    var comfort := _whole(page.comfort,100.0)
    var number := str(page.number)
    _line(number,Vector2(LEFT+(PLATE.x-_width(number,14))*0.5,top+18.0),PLATE.x,14,Plate.BRIGHT)
    var x := LEFT+PLATE.x+8.0
    var room := right-STARS_LEFT-x
    var title := _line(page.title,Vector2(x,top+18.0),room,14,TEXT)
    var after := _width(title.text,title.size)+10.0
    _line(page.van,Vector2(x+after,top+18.0),room-after,12,DIM)
    for i in MAX_STARS:
        stars.append({"route":page.number,"at":Vector2(right-32.0+13.0*i,top+13.0),"lit":i<earned})
    var count: int = page.stops.size()
    var record := "лучший комфорт %d %%" % comfort if earned>0 or comfort>0 else "ещё не пройден"
    _line("%s  ·  %d %s  ·  %s" % [record,count,"остановки" if count<5 else "остановок",LogbookPage.km(page.metres)],Vector2(LEFT,top+36.0),right-LEFT,12,TEXT)
    _line(" → ".join(PackedStringArray(page.stops)),Vector2(LEFT,top+51.0),right-LEFT,11,DIM)

func _line(words: String, at: Vector2, width: float, font_size: int, color: Color) -> Dictionary:
    var fitted := fit(words,width,font_size)
    lines.append({"text":fitted[0],"at":at,"size":fitted[1],"color":color})
    return lines[-1]

func _draw() -> void:
    draw_rect(Rect2(Vector2(4,4),size-Vector2(8,8)),Color("#263b34"))
    if _shown.is_empty():
        return
    for i: int in _shown[0].size():
        var top := BLOCKS+BLOCK*i
        draw_line(Vector2(LEFT,top-1.0),Vector2(size.x-MARGIN,top-1.0),Color("#354a41"),1)
        draw_rect(Rect2(Vector2(LEFT,top+4.5),PLATE),Plate.BOARD_COLOR)
    for star in stars:
        draw_colored_polygon(LogbookPage.star_shape(star.at),AMBER if star.lit else LogbookPage.UNLIT)
    for line in lines:
        draw_string(ThemeDB.fallback_font,line.at,line.text,HORIZONTAL_ALIGNMENT_LEFT,-1,line.size,line.color)
