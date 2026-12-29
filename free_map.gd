extends Control
## Fixed overview: +Z is up (the usual starting direction) and -X is right.
## Apply the same handed projection to positions, roads, destinations and heading.
## The still part (paper, roads, places, stops, job diamonds) is drawn into `paper` only when it changes;
## `_draw` lays that picture and puts the dash lines, the trailers and the arrow on it every frame.
const PAPER := Color("#263b34")
const ROAD := Color("#92866d")
const ROAD_WIDTH := 2.6 # px on the large map
const BUS_WIDTH := 3.0 # the same
const BUS_STOP := Color("#f2c94c")
const BUS_LIT := 0.4 # how much lighter the line is during a lap
const BUS_DONE := 0.35 # alpha of the travelled part
const AMBER := Color("#ffd487") # the marker of the goal
const DASH := Color(1.0,.73,.28,.62) # the way to it
var bounds: Rect2
var paths: Array = []
var places: Array = []
var point := Vector2.ZERO
var heading := Vector2.UP
var large := false
var section_points := PackedVector2Array()
var discovered: Dictionary = {}
var taxi_stops: Array = []
var taxi_target := -1
var haul_target: Variant = null # Vector2 or null
var bus_target: Variant = null # the same
var bus_state: Dictionary = {}
# The route of the bus on the paper of this map, projected once per state.
var bus_done := PackedVector2Array() # behind
var bus_ahead := PackedVector2Array()
var bus_stops := PackedVector2Array()
var bus_ahead_color := Color.WHITE
var bus_done_color := Color.WHITE
var trailers: Array[RigidBody3D] = []
var towed: RigidBody3D
var trailer_marks := PackedVector2Array() # the icons of the last frame
var paper: SubViewport
var paper_draws := 0 # how many times the still part was drawn
var _ink: Node2D # draws inside `paper`
var _origin := Vector2.ZERO # where the picture lies, in the units of the map
var _extent := Vector2.ZERO
var _stale := true
var _found := 0 # places found when the paper was drawn

func set_taxi(stops: Array, target: int) -> void:
    if stops.size()==taxi_stops.size() and taxi_target==target: return
    taxi_stops=stops
    taxi_target=target
    refresh_paper()

## Where the cargo goes, as x and z, or null without a haul.
func set_haul(target: Variant) -> void:
    if haul_target==target: return
    haul_target=target
    refresh_paper()

## The route of the bus, SharkBus.map_state(); {} takes it away. Call it after setup().
func set_bus(state: Dictionary) -> void:
    if is_same(state,bus_state) or (state.is_empty() and bus_state.is_empty()): return
    bus_state=state
    bus_target=state.get("next")
    var color: Color=state.get("color",Color.WHITE)
    bus_ahead_color=color if bus_target==null else color.lightened(BUS_LIT)
    bus_done_color=Color(color,BUS_DONE)
    bus_stops=_projected(state.get("stops",PackedVector2Array()))
    var line:=_projected(state.get("line",PackedVector2Array()))
    var done: int=state.get("done",0)
    bus_done=line.slice(0,done)
    bus_ahead=line.slice(maxi(done-1,0)) if done<line.size() else PackedVector2Array()
    refresh_paper()

func _projected(points: PackedVector2Array) -> PackedVector2Array:
    var out:=PackedVector2Array()
    for p in points: out.append(_at(p))
    return out

func setup(region: Rect2, map_paths: Array, landmarks: Array, track: PackedVector3Array, full_size: bool) -> void:
    bounds = region
    paths = map_paths
    places = landmarks
    large = full_size
    for p: Vector3 in track:
        section_points.append(Vector2(p.x,p.z))
    refresh_paper()

func track(p: Vector3, direction: Vector3) -> void:
    point = Vector2(p.x,p.z)
    var planar := Vector2(direction.x,direction.z)
    if bounds.size.x > 0.1 and bounds.size.y > 0.1:
        heading = (_at(point+planar)-_at(point)).normalized()
    if discovered.size()!=_found:
        refresh_paper()
    if visible:
        queue_redraw()

func _ready() -> void:
    paper = SubViewport.new()
    paper.transparent_bg = true # the margin around the paper shows the panel behind it
    paper.disable_3d = true
    paper.gui_disable_input = true
    paper.size = Vector2i(2,2) # sized when the map is first seen
    paper.oversampling = true
    add_child(paper)
    _ink = Node2D.new()
    _ink.draw.connect(_paint)
    paper.add_child(_ink)
    get_viewport().size_changed.connect(refresh_paper)
    refresh_paper()

func _notification(what: int) -> void:
    match what:
        NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_RESIZED:
            refresh_paper() # Android may have lost the picture with the GL context
        NOTIFICATION_VISIBILITY_CHANGED:
            if is_visible_in_tree() and (_stale or discovered.size()!=_found):
                refresh_paper()

## Draws the still part again: now if the map is on screen, else when it is next shown.
func refresh_paper() -> void:
    _stale = true
    if paper==null or not is_visible_in_tree() or bounds.size.x<=0.1:
        return
    # One texel of the picture is one pixel of the screen, so lines and text stay as sharp as drawn directly.
    var screen := get_viewport().get_final_transform()*get_global_transform_with_canvas()
    var scale := screen.get_scale()
    var shift := screen.origin-screen.origin.floor()
    var pixels := Vector2i((size*scale+shift).ceil())
    if paper.size!=pixels:
        paper.size = pixels
    paper.oversampling_override = scale.y # the text is rasterized for the screen, not for the units of the map
    _ink.transform = Transform2D(0.0,scale,0.0,shift)
    _origin = -shift/scale
    _extent = Vector2(pixels)/scale
    paper.render_target_update_mode = SubViewport.UPDATE_ONCE
    _ink.queue_redraw()
    queue_redraw()

func _at(p: Vector2) -> Vector2:
    var offset := (p-bounds.position)/bounds.size
    var gutter := 20.0 if large else 7.0
    var region := size-Vector2.ONE*gutter*2.0
    return Vector2(gutter+(1.0-offset.x)*region.x,gutter+(1.0-offset.y)*region.y)

func _paint() -> void:
    if not is_visible_in_tree():
        return # asked for while on screen, hidden since: it stays stale
    _stale = false
    _found = discovered.size()
    paper_draws += 1
    var bounds_rect := Rect2(Vector2(4,4),size-Vector2(8,8))
    _ink.draw_rect(bounds_rect,PAPER)
    if large:
        for i in range(1,8):
            var x := size.x * i / 8.0
            var y := size.y * i / 8.0
            _ink.draw_line(Vector2(x,6),Vector2(x,size.y-6),Color("#354a41"),1)
            _ink.draw_line(Vector2(6,y),Vector2(size.x-6,y),Color("#354a41"),1)
    for path in paths:
        var projected := PackedVector2Array()
        for p: Vector2 in path:
            projected.append(_at(p))
        if projected.size()>1:
            _ink.draw_polyline(projected,ROAD,ROAD_WIDTH if large else 1.0,true)
    var trial := PackedVector2Array()
    for p: Vector2 in section_points:
        trial.append(_at(p))
    if trial.size()>1:
        _ink.draw_polyline(trial,Color("#e2b77f"),3.4 if large else 2.0,true)
    var line_width:=BUS_WIDTH if large else 1.0
    if bus_done.size()>1:
        _ink.draw_polyline(bus_done,bus_done_color,line_width,true)
    if bus_ahead.size()>1:
        _ink.draw_polyline(bus_ahead,bus_ahead_color,line_width,true)
    for item: Dictionary in places:
        var pos := _at(Vector2(item["x"],item["z"]))
        var color: Color = item.get("color",Color("#cfad75"))
        var id: String = item.get("id","")
        var new_site := not id.is_empty()
        var reached := new_site and discovered.has(id)
        if new_site and large:
            _ink.draw_circle(pos,7.3,Color(0.06,0.11,0.09,0.92))
        if new_site and not reached:
            _ink.draw_arc(pos,4.9 if large else 2.5,0,TAU,18,color,1.8,true)
        else:
            _ink.draw_circle(pos,4.6 if new_site and large else (3.4 if large else 2.0),color)
        if large:
            var label: String = item.get("map_name",item["name"])
            var font := ThemeDB.fallback_font
            var fs := 13 if new_site else 11
            var width := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
            var at := pos+Vector2(8,-5)
            if pos.x+width+13.0>size.x: at.x=pos.x-width-9.0
            _ink.draw_string(font,at+Vector2(1,1),label,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,Color("#172520"))
            _ink.draw_string(font,at,label,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,color if new_site else Color("#d9cdb2"))
    for stop in bus_stops:
        if large:
            _ink.draw_rect(Rect2(stop-Vector2(4,4),Vector2(8,8)),Color("#172520"))
            _ink.draw_rect(Rect2(stop-Vector2(3,3),Vector2(6,6)),BUS_STOP)
        else:
            _ink.draw_circle(stop,1.5,BUS_STOP)
    for mark: Dictionary in _marks():
        var radius := _mark_radius()
        _ink.draw_circle(mark.at,radius+2.0,Color("#263029"))
        _ink.draw_colored_polygon(PackedVector2Array([mark.at+Vector2(0,-radius),mark.at+Vector2(radius,0),mark.at+Vector2(0,radius),mark.at+Vector2(-radius,0)]),mark.color)

## Markers of the jobs, the later over the earlier; the tag of each, from `tag_x`, only on the large map.
func _marks() -> Array[Dictionary]:
    var marks: Array[Dictionary] = []
    for i in taxi_stops.size():
        var target := i==taxi_target
        marks.append({"at":_at(taxi_stops[i]["park"]),"color":AMBER if target else Color("#81cede"),"tag":("ЦЕЛЬ %02d" if target else "ТАКСИ %02d") % (i+1),"tag_x":-27.0})
    if haul_target!=null:
        marks.append({"at":_at(haul_target),"color":AMBER,"tag":"РЕЙС","tag_x":-16.0})
    if bus_target!=null:
        marks.append({"at":_at(bus_target),"color":AMBER,"tag":"СЛЕД.","tag_x":-18.0,"bus":true})
    return marks

func _mark_radius() -> float:
    return 7.0 if large else 3.4

func _draw() -> void:
    if bounds.size.x <= 0.1:
        return
    draw_texture_rect(paper.get_texture(),Rect2(_origin,_extent),false)
    var here := _at(point).clamp(Vector2(7,7),size-Vector2(7,7))
    var marks := _marks()
    # A dash lies under the markers, and these are in the picture: each one it runs into is put back over it.
    # The tags of the large map are not in the picture: they are written here, after the dash under them.
    if taxi_target>=0 and taxi_target<taxi_stops.size():
        var to := _at(taxi_stops[taxi_target]["park"])
        draw_dashed_line(here,to,DASH,1.7 if large else 1.0,7.0 if large else 4.0)
        _uncover(marks,here,to)
    _write_tags(marks.filter(func(mark: Dictionary) -> bool: return not mark.has("bus")))
    var of_bus := marks.filter(func(mark: Dictionary) -> bool: return mark.has("bus"))
    if large and bus_target!=null:
        draw_dashed_line(here,_at(bus_target),DASH,1.7,7.0)
        _uncover(of_bus,here,_at(bus_target))
    _write_tags(of_bus)
    var direction := heading if heading.length()>0.1 else Vector2.UP
    var right := direction.orthogonal()
    var radius := 13.0 if large else 6.0
    trailer_marks.clear()
    for trailer: RigidBody3D in trailers:
        if not is_instance_valid(trailer) or trailer == towed:
            continue
        var p := trailer.global_position
        var icon := _at(Vector2(p.x,p.z))
        trailer_marks.append(icon)
        var s := 5.2 if large else 2.3
        var box := Rect2(icon-Vector2(s,s*0.7),Vector2(s*2.0,s*1.4))
        draw_rect(box,Color("#342a1d"))
        # The outline, a pixel wide over the edge of the box. As rectangles all the icons are one draw call.
        var rim := Color("#efc27c")
        var at := box.position-Vector2(0.5,0.5)
        draw_rect(Rect2(at,Vector2(box.size.x+1.0,1.0)),rim)
        draw_rect(Rect2(at+Vector2(0,box.size.y),Vector2(box.size.x+1.0,1.0)),rim)
        draw_rect(Rect2(at+Vector2(0,1),Vector2(1.0,box.size.y-1.0)),rim)
        draw_rect(Rect2(at+Vector2(box.size.x,1),Vector2(1.0,box.size.y-1.0)),rim)
    draw_colored_polygon(PackedVector2Array([here+direction*radius,here-direction*radius*.55+right*radius*.62,here-direction*radius*.26,here-direction*radius*.55-right*radius*.62]),Color("#fff6e3"))

## The markers that a line from `from` to `to` runs into, taken from the picture.
func _uncover(marks: Array[Dictionary], from: Vector2, to: Vector2) -> void:
    var radius := _mark_radius()+2.0
    for mark: Dictionary in marks:
        var at: Vector2 = mark.at
        if Geometry2D.get_closest_point_to_segment(at,from,to).distance_to(at)>=radius+1.0:
            continue
        var circle := PackedVector2Array()
        var uvs := PackedVector2Array()
        for i in 32:
            var p := at+Vector2.from_angle(TAU*i/32)*radius
            circle.append(p)
            uvs.append((p-_origin)/_extent)
        draw_colored_polygon(circle,Color.WHITE,uvs,paper.get_texture())

func _write_tags(marks: Array[Dictionary]) -> void:
    if not large:
        return
    for mark: Dictionary in marks:
        draw_string(ThemeDB.fallback_font,mark.at+Vector2(mark.tag_x,20),mark.tag,HORIZONTAL_ALIGNMENT_LEFT,-1,12,mark.color)
