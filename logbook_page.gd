extends Control
## Logbook page of the map panel: places on the left, counters and sections with stars on the right.
const AMBER := Color("#e6bc7e")
const TEXT := Color("#e8e2d0")
const DIM := Color("#8b9c91")
const UNLIT := Color("#4a5f55")
const SPLIT := 201.0
const RESULTS_LEFT := SPLIT+10.0
const RESULTS_MARGIN := 12.0
const STARS_WIDTH := 44.0
const MIN_FONT := 10
var book
var places: Array = []
var sections: Array = [] # [{"title", "stars", "of", "rows": [[text, stars], …]}]; -1 stars: a row without stars

func refresh(book, places: Array, sections: Array) -> void:
    self.book = book
    self.places = places
    self.sections = sections
    queue_redraw()

static func place_rows(book, places: Array) -> Array:
    var rows := []
    for site: Dictionary in places:
        if site.has("id"):
            rows.append([site["name"],book.places.has(site["id"])])
    return rows

static func stat_rows(book) -> Array[String]:
    return [
        "Пробег  "+km(book.count("ground_m")),
        "Налёт  "+km(book.count("air_m")),
        "Такси  %d" % book.count("taxi"),
        "Мойки  %d" % book.count("washes"),
        "Картон  %d" % book.count("houses")]

static func km(metres: float) -> String:
    return ("%.1f км" % (metres/1000.0)).replace(".",",")

## Free width of a section row on a page this wide; -1 stars: a row without stars.
static func row_width(page_width: float, stars: int) -> float:
    return page_width-RESULTS_MARGIN-RESULTS_LEFT-(STARS_WIDTH if stars>=0 else 0.0)

func _draw() -> void:
    draw_rect(Rect2(Vector2(4,4),size-Vector2(8,8)),Color("#263b34"))
    if book==null:
        return
    draw_line(Vector2(SPLIT,14),Vector2(SPLIT,size.y-14),Color("#354a41"),1)
    _draw_places()
    _draw_results()

func _draw_places() -> void:
    var rows := place_rows(book,places)
    var step := (size.y-16.0)/maxf(rows.size(),13.0)
    for i in rows.size():
        var y := 8.0+step*(i+0.5)
        if rows[i][1]:
            draw_circle(Vector2(17,y),4.6,AMBER)
        else:
            draw_arc(Vector2(17,y),4.2,0,TAU,18,DIM,1.6,true)
        _text(rows[i][0],Vector2(28,y+4.5),SPLIT-32.0,12,TEXT if rows[i][1] else DIM)

func _draw_results() -> void:
    var left := RESULTS_LEFT
    var right := size.x-RESULTS_MARGIN
    var y := 25.0
    for row in stat_rows(book):
        _text(row,Vector2(left,y),right-left,13,TEXT)
        y += 17.0
    for section: Dictionary in sections:
        y += 9.0
        var total := "%d / %d" % [section["stars"],section["of"]]
        var total_x := right-ThemeDB.fallback_font.get_string_size(total,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
        _text(section["title"],Vector2(left,y),total_x-left-22.0,13,AMBER)
        _star(Vector2(total_x-10.0,y-4.5),AMBER)
        _text(total,Vector2(total_x,y),-1,13,AMBER)
        y += 17.0
        for row: Array in section["rows"]:
            var stars: int = row[1]
            _text(row[0],Vector2(left,y),row_width(size.x,stars),12,TEXT)
            if stars>=0:
                for i in 3:
                    _star(Vector2(right-31.0+13.0*i,y-4.0),AMBER if i<stars else UNLIT)
            y += 16.0

## Text wider than `width` gets a smaller font, down to MIN_FONT; -1 means no limit.
func _text(words: String, at: Vector2, width: float, font_size: int, color: Color) -> void:
    var font := ThemeDB.fallback_font
    while width>0.0 and font_size>MIN_FONT and font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x>width:
        font_size -= 1
    draw_string(font,at,words,HORIZONTAL_ALIGNMENT_LEFT,width,font_size,color)

func _star(center: Vector2, color: Color) -> void:
    draw_colored_polygon(star_shape(center),color)

static func star_shape(center: Vector2) -> PackedVector2Array:
    var points := PackedVector2Array()
    for i in 10:
        points.append(center+Vector2.UP.rotated(TAU*i/10.0)*(5.6 if i%2==0 else 2.5))
    return points
