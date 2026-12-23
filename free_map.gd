extends Control
## Fixed overview: +Z is up (the usual starting direction) and -X is right.
## Apply the same handed projection to positions, roads, destinations and heading.
const BUS_STOP := Color("#f2c94c")
const BUS_LIT := 0.4 # how much lighter the line is during a lap
const BUS_DONE := 0.35 # alpha of the travelled part
const BUS_CASING := Color("#172520",0.8) # under the line: olive would not stand out from the roads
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

func set_taxi(stops: Array, target: int) -> void:
    if stops.size()==taxi_stops.size() and taxi_target==target: return
    taxi_stops=stops
    taxi_target=target
    if visible: queue_redraw()

## Where the cargo goes, as x and z, or null without a haul.
func set_haul(target: Variant) -> void:
    if haul_target==target: return
    haul_target=target
    if visible: queue_redraw()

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
    if visible: queue_redraw()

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
    queue_redraw()

func track(p: Vector3, direction: Vector3) -> void:
    point = Vector2(p.x,p.z)
    var planar := Vector2(direction.x,direction.z)
    if bounds.size.x > 0.1 and bounds.size.y > 0.1:
        heading = (_at(point+planar)-_at(point)).normalized()
    if visible:
        queue_redraw()

func _at(p: Vector2) -> Vector2:
    var offset := (p-bounds.position)/bounds.size
    var gutter := 20.0 if large else 7.0
    var region := size-Vector2.ONE*gutter*2.0
    return Vector2(gutter+(1.0-offset.x)*region.x,gutter+(1.0-offset.y)*region.y)

func _draw() -> void:
    if bounds.size.x <= 0.1:
        return
    var bounds_rect := Rect2(Vector2(4,4),size-Vector2(8,8))
    draw_rect(bounds_rect,Color("#263b34"))
    if large:
        for i in range(1,8):
            var x := size.x * i / 8.0
            var y := size.y * i / 8.0
            draw_line(Vector2(x,6),Vector2(x,size.y-6),Color("#354a41"),1)
            draw_line(Vector2(6,y),Vector2(size.x-6,y),Color("#354a41"),1)
    for path in paths:
        var projected := PackedVector2Array()
        for p: Vector2 in path:
            projected.append(_at(p))
        if projected.size()>1:
            draw_polyline(projected,Color("#92866d"),2.6 if large else 1.0,true)
    var trial := PackedVector2Array()
    for p: Vector2 in section_points:
        trial.append(_at(p))
    if trial.size()>1:
        draw_polyline(trial,Color("#e2b77f"),3.4 if large else 2.0,true)
    # The travelled part has no casing.
    var line_width:=2.2 if large else 1.0
    if bus_done.size()>1:
        draw_polyline(bus_done,bus_done_color,line_width,true)
    if bus_ahead.size()>1:
        draw_polyline(bus_ahead,BUS_CASING,line_width+(2.0 if large else 1.0),true)
        draw_polyline(bus_ahead,bus_ahead_color,line_width,true)
    for item: Dictionary in places:
        var pos := _at(Vector2(item["x"],item["z"]))
        var color: Color = item.get("color",Color("#cfad75"))
        var id: String = item.get("id","")
        var new_site := not id.is_empty()
        var reached := new_site and discovered.has(id)
        if new_site and large:
            draw_circle(pos,7.3,Color(0.06,0.11,0.09,0.92))
        if new_site and not reached:
            draw_arc(pos,4.9 if large else 2.5,0,TAU,18,color,1.8,true)
        else:
            draw_circle(pos,4.6 if new_site and large else (3.4 if large else 2.0),color)
        if large:
            var label: String = item.get("map_name",item["name"])
            var font := ThemeDB.fallback_font
            var fs := 13 if new_site else 11
            var width := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
            var at := pos+Vector2(8,-5)
            if pos.x+width+13.0>size.x: at.x=pos.x-width-9.0
            draw_string(font,at+Vector2(1,1),label,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,Color("#172520"))
            draw_string(font,at,label,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,color if new_site else Color("#d9cdb2"))
    var here := _at(point).clamp(Vector2(7,7),size-Vector2(7,7))
    for stop in bus_stops:
        if large:
            draw_rect(Rect2(stop-Vector2(4,4),Vector2(8,8)),Color("#172520"))
            draw_rect(Rect2(stop-Vector2(3,3),Vector2(6,6)),BUS_STOP)
        else:
            draw_circle(stop,1.5,BUS_STOP)
    if not taxi_stops.is_empty():
        if taxi_target >= 0 and taxi_target < taxi_stops.size():
            draw_dashed_line(here,_at(taxi_stops[taxi_target]["park"]),Color(1.0,.73,.28,.62),1.7 if large else 1.0,7.0 if large else 4.0)
        for i in taxi_stops.size():
            var center := _at(taxi_stops[i]["park"])
            var target := i==taxi_target
            _diamond(center,Color("#ffd487") if target else Color("#81cede"),"ЦЕЛЬ %02d" % (i+1) if target else "ТАКСИ %02d" % (i+1),-27.0)
    if haul_target!=null:
        _diamond(_at(haul_target),Color("#ffd487"),"РЕЙС",-16.0)
    if bus_target!=null:
        if large:
            draw_dashed_line(here,_at(bus_target),Color(1.0,.73,.28,.62),1.7,7.0)
        _diamond(_at(bus_target),Color("#ffd487"),"СЛЕД.",-18.0)
    var direction := heading if heading.length()>0.1 else Vector2.UP
    var right := direction.orthogonal()
    var radius := 13.0 if large else 6.0
    for trailer: RigidBody3D in trailers:
        if not is_instance_valid(trailer) or trailer == towed:
            continue
        var p := trailer.global_position
        var icon := _at(Vector2(p.x,p.z))
        var s := 5.2 if large else 2.3
        draw_rect(Rect2(icon-Vector2(s,s*0.7),Vector2(s*2.0,s*1.4)),Color("#342a1d"))
        draw_rect(Rect2(icon-Vector2(s,s*0.7),Vector2(s*2.0,s*1.4)),Color("#efc27c"),false,1.0)
    draw_colored_polygon(PackedVector2Array([here+direction*radius,here-direction*radius*.55+right*radius*.62,here-direction*radius*.26,here-direction*radius*.55-right*radius*.62]),Color("#fff6e3"))

## Marker of a job; the tag below it, from `tag_x`, only on the large map.
func _diamond(center: Vector2, color: Color, tag: String, tag_x: float) -> void:
    var radius := 7.0 if large else 3.4
    draw_circle(center,radius+2.0,Color("#263029"))
    draw_colored_polygon(PackedVector2Array([center+Vector2(0,-radius),center+Vector2(radius,0),center+Vector2(0,radius),center+Vector2(-radius,0)]),color)
    if large:
        draw_string(ThemeDB.fallback_font,center+Vector2(tag_x,20),tag,HORIZONTAL_ALIGNMENT_LEFT,-1,12,color)
