extends Node3D
## Optional cargo hauls, graded by care and not by time. Coupling a trailer starts its haul; standing in the
## unloading zone delivers it. Taking the flatbed 8×8 starts the fifth haul: its gifts go to three houses. This node
## paints the zones, follows the integrity of every cargo, keeps the stars in the logbook and words the messages. It
## only observes, except that a delivered or tipped trailer goes back to its bay and the boxes move from the flatbed to
## the houses.
const Care = preload("res://cargo_care.gd")
const Routes = preload("res://haul_routes.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const EightArt = preload("res://eight_by_eight_art.gd")
const SummitLayout = preload("res://summit_layout.gd")
const FLATBED := 1 # variant of the 8×8 that carries the gifts
const HOLD := 1.5 # s of standing in the zone
const STOP_SPEED := 0.3
const RETURN_DISTANCE := 120.0 # m from the vehicle to a delivered trailer, or to one on its side
const HINT_DISTANCE := 300.0 # m from a trailer to its zone, where the hint of the route is said again
const MAX_STARS := 15 # five hauls, three stars each
const AMBER := Color("#e6bc7e")
const PAINT := Color("#b87f42") # in the sun it looks #ffd487, like the diamond of the goal on the map
const PANEL := Color("#303e43")
const POST := Color("#626966")
const PAINT_WIDTH := 0.22
const PAINT_LIFT := 0.05 # m above the ground
const STREET_LIFT := 0.10 # m, the asphalt of the town and its dashed line lie up to 6 cm above `sample`
const GIFT_HOLD := 2.0 # s of standing at a house

enum State {HOME,ON_WAY,DELIVERED}

## One trailer with its cargo. The integrity stays with it until it is home again.
class TrailerHaul:
    var route: Dictionary
    var trailer: RigidBody3D
    var care := Care.new()
    var state := State.HOME
    var came_near := false # within HINT_DISTANCE of the zone in this haul

var improved := false # a new record; the game reads and clears it
var course: Node3D
var car: Vehicle
var rig: Node
var book
var notices # notice_queue.gd, shared with the trials
var gift_care := Care.new()
var piles: Array[Node3D] = [] # gifts put down at the houses in the last run
var _touch := false
var _hauls: Array[TrailerHaul] = []
var _coupled: TrailerHaul # behind the vehicle now
var _still := 0.0 # s of standing in the zone
var _gift_skin: Node3D # body with the boxes
var _gift_stops: Array = [] # still to visit; a run goes on as long as there are any
var _gift_still := 0.0 # s of standing at one of them
var _gifts_flew := false
var _gifts_said: Array[String] = [] # texts of the run that may still wait
var _materials := {} # of the zones, by colour and cull mode

func setup(course: Node3D, car: Vehicle, rig: Node, book, notices, touch: bool) -> void:
    self.course = course
    self.car = car
    self.rig = rig
    self.book = book
    self.notices = notices
    _touch = touch
    for route: Dictionary in Routes.TRAILER_ROUTES:
        var haul := TrailerHaul.new()
        haul.route = route
        haul.trailer = rig.trailers[route["kind"]]
        _hauls.append(haul)
        _build_zone(route["center"],route["yaw"],Routes.ZONE_SIZE,"ВЫГРУЗКА · "+route["title"].to_upper(),PAINT_LIFT)
    for stop: Dictionary in Routes.GIFT_STOPS:
        _build_zone(stop["center"],stop["yaw"],Routes.GIFT_ZONE_SIZE,Routes.GIFTS["title"].to_upper(),STREET_LIFT)

## Once per physics frame. Outside free roam everything waits as it is; a trailer cannot fly, so a flight matters
## only for the gifts.
func step(dt: float, eligible: bool, airborne: bool) -> void:
    _couple(_haul_of(rig.attached) if eligible else null)
    if not eligible:
        return
    for haul in _hauls:
        if haul!=_coupled:
            _step_parked(haul)
    if _coupled!=null and _coupled.state==State.ON_WAY:
        _step_towed(dt,_coupled)
    if _gifts_under_way():
        _step_gifts(dt,airborne)

## The game calls this before a recovery moves the vehicle: the cargo pays for it, except a trailer in its own bay,
## where it is whole again as soon as it is uncoupled. `_coupled` is as old as the last step, so the rig is asked too.
func rescued() -> void:
    var towed: bool = _under_way() and rig.attached==_coupled.trailer and not rig.at_home(_coupled.trailer)
    if not towed and not _gifts_under_way():
        return
    notices.hold(notices.MESSAGE_TIME) # the game says something about the recovery itself
    var words := "Груз пострадал: −%d %%" % roundi(Care.RESCUE)
    if towed:
        _coupled.care.penalize(Care.RESCUE)
        notices.push(words)
        _gifts_said = _gifts_said.filter(func(text: String) -> bool: return text!=words) # the end of the gifts must not take it back
    if _gifts_under_way():
        gift_care.penalize(Care.RESCUE)
        gift_care.skip(Care.SETTLE)
        if not towed: # one message for both
            _say_gifts(words)

## The game calls this after a swap; `skin` is the body of the new vehicle. The flatbed comes with a full load, any
## other vehicle ends the run without a word.
func vehicle_changed(variant: int, skin: Node3D) -> void:
    _take_gifts_back()
    _gift_stops = []
    for pile in piles:
        pile.queue_free()
    piles.clear()
    if variant!=FLATBED:
        return
    _gift_skin = skin
    _gift_stops = Routes.GIFT_STOPS.duplicate()
    _gift_still = 0.0
    _gifts_flew = false
    gift_care.reset()
    gift_care.skip(Care.SETTLE)
    EightArt.set_gift_count(skin,EightArt.GIFT_COUNT)
    notices.hold(notices.MESSAGE_TIME) # the game names the new vehicle first
    _say_gifts("Подарки в кузове: развези по трём домам Северного  ·  "+_where())

## Line under the messages while a cargo is on its way, or "". A trailer goes before the gifts.
func hud() -> String:
    if _under_way():
        return _line(_coupled.care,_coupled.route["to"],_flat(_coupled.trailer.global_position).distance_to(_coupled.route["center"]))
    if _gifts_under_way():
        return _line(gift_care,Routes.GIFTS["to"],_flat(car.global_position).distance_to(_next_stop()["center"]))
    return ""

## Where the cargo goes, as x and z, or null. The gifts go to the nearest house that has none yet.
func target() -> Variant:
    if _under_way():
        return _coupled.route["center"]
    return _next_stop()["center"] if _gifts_under_way() else null

## Section of the logbook page: one row per haul.
func section() -> Dictionary:
    return {"title":"РЕЙСЫ","stars":total_stars(),"of":MAX_STARS,"rows":_rows()}

func total_stars() -> int:
    return _rows().reduce(func(sum: int, row: Array) -> int: return sum+row[1],0)

## Integrity of the cargo on the trailer of this kind, or null when it has no route.
func care(kind: int) -> Care:
    for haul in _hauls:
        if haul.route["kind"]==kind:
            return haul.care
    return null

func _rows() -> Array:
    var rows := []
    for haul in _hauls:
        rows.append(_row(haul.route))
    rows.append(_row(Routes.GIFTS))
    return rows

func _row(haul: Dictionary) -> Array:
    return ["%s → %s" % [haul["title"],haul["to"]],_stars(haul["id"])]

func _line(cargo: Care, to: String, metres: float) -> String:
    return "ГРУЗ %d %%  ·  %s  %d м" % [_percent(cargo),to,roundi(metres)]

func _stars(id: String) -> int:
    return clampi(int(book.record("haul/"+id)),0,3) # the file may be edited by hand

func _haul_of(trailer: RigidBody3D) -> TrailerHaul:
    for haul in _hauls:
        if trailer!=null and haul.trailer==trailer:
            return haul
    return null

func _under_way() -> bool:
    return _coupled!=null and _coupled.state==State.ON_WAY

## Follows the coupling. Only a trailer from its bay starts a new haul, any other one goes on with its own.
func _couple(haul: TrailerHaul) -> void:
    if haul==_coupled:
        return
    if _coupled!=null:
        _take_back(_coupled)
    _coupled = haul
    _still = 0.0
    if haul==null:
        return
    haul.care.skip(Care.SETTLE)
    if haul.state==State.HOME:
        haul.state = State.ON_WAY
        haul.came_near = false
        notices.push(_call(haul))
        if haul.route.has("hint"):
            notices.push(haul.route["hint"])

## The texts of the start have no sense once the haul is off or over.
func _take_back(haul: TrailerHaul) -> void:
    notices.withdraw(_call(haul))
    notices.withdraw(haul.route.get("hint",""))

func _call(haul: TrailerHaul) -> String:
    return "Рейс: %s → %s  ·  %s" % [haul.route["title"],haul.route["to"],_where()]

func _where() -> String:
    return "цель — на карте" if _touch else "K — карта"

func _step_towed(dt: float, haul: TrailerHaul) -> void:
    var trailer := haul.trailer
    haul.care.step(dt,trailer.linear_velocity,trailer.global_basis.y)
    # The origin of a trailer is the centre of its axle.
    var at := _flat(trailer.global_position)
    if not haul.came_near and at.distance_to(haul.route["center"])<=HINT_DISTANCE:
        haul.came_near = true
        if haul.route.has("hint"):
            notices.withdraw(haul.route["hint"]) # the one of the start may still wait
            notices.push(haul.route["hint"])
    var inside := Routes.inside(haul.route["center"],haul.route["yaw"],Routes.ZONE_SIZE,at)
    _still = _still+dt if inside and car.linear_velocity.length()<STOP_SPEED else 0.0
    if _still<HOLD:
        return
    haul.state = State.DELIVERED
    _take_back(haul)
    var stars := Care.stars(haul.care.integrity,false)
    improved = book.submit("haul/"+haul.route["id"],stars) or improved
    notices.push("Доставлено: %s  ·  груз %d %%  ·  звёзд: %d из 3" % [haul.route["title"],_percent(haul.care),stars])

## A trailer that is not coupled: whole again in its bay, and brought there once the player has left it behind, if it
## is delivered or nobody can tow it any more.
func _step_parked(haul: TrailerHaul) -> void:
    if haul.state==State.HOME:
        return
    if not rig.at_home(haul.trailer) and haul.trailer.global_position.distance_to(car.global_position)>RETURN_DISTANCE and (haul.state==State.DELIVERED or _lost(haul.trailer)) and rig.home_free(haul.trailer):
        rig.park_home(haul.trailer)
        notices.push(haul.route["returned"])
    if rig.at_home(haul.trailer):
        haul.state = State.HOME
        haul.care.reset()

## On its side the coupling throws the vehicle over; on the big rock beside its road, or in the air over it, no vehicle
## comes near.
func _lost(trailer: RigidBody3D) -> bool:
    var at := trailer.global_position
    return trailer.global_basis.y.y<Care.TIPPED_UP or not SummitLayout.may_return(at,course.land(at.x,at.z)) or SummitLayout.BOUNDS.has_point(_flat(at)) and at.y-course.sample(at.x,at.z)>1.5

func _gifts_under_way() -> bool:
    return not _gift_stops.is_empty()

func _next_stop() -> Dictionary:
    var at := _flat(car.global_position)
    return _gift_stops.reduce(func(best: Dictionary, stop: Dictionary) -> Dictionary:
        return stop if at.distance_to(stop["center"])<at.distance_to(best["center"]) else best)

func _say_gifts(words: String) -> void:
    _gifts_said.append(words)
    notices.push(words)

func _take_gifts_back() -> void:
    for words in _gifts_said:
        notices.withdraw(words)
    _gifts_said.clear()

func _step_gifts(dt: float, airborne: bool) -> void:
    if airborne:
        gift_care.skip(Care.SETTLE) # still runs after the landing
        _gift_still = 0.0
        if not _gifts_flew:
            _gifts_flew = true
            notices.hold(notices.MESSAGE_TIME) # the game speaks about the take-off itself
            _say_gifts("Подарки по воздуху: за аккуратность звёзд не будет")
        return
    gift_care.step(dt,car.linear_velocity,car.global_basis.y)
    var stop := _next_stop() # the stops do not overlap, so the vehicle can only be inside the nearest one
    var inside := Routes.inside(stop["center"],stop["yaw"],Routes.GIFT_ZONE_SIZE,_flat(car.global_position))
    _gift_still = _gift_still+dt if inside and car.linear_velocity.length()<STOP_SPEED else 0.0
    if _gift_still>=GIFT_HOLD:
        _gift_still = 0.0
        _give_gifts(stop)

## One share of the boxes goes from the flatbed to the house.
func _give_gifts(stop: Dictionary) -> void:
    _gift_stops.erase(stop)
    var of := Routes.GIFT_STOPS.size()
    var given := of-_gift_stops.size()
    @warning_ignore("integer_division")
    var share := EightArt.GIFT_COUNT/of
    EightArt.set_gift_count(_gift_skin,share*_gift_stops.size())
    _put_down(stop,share)
    if _gifts_under_way():
        _say_gifts("Подарки доставлены: %d из %d" % [given,of])
        return
    _take_gifts_back()
    var stars := Care.stars(gift_care.integrity,_gifts_flew)
    improved = book.submit("haul/"+Routes.GIFTS["id"],stars) or improved
    notices.push("Все подарки доставлены  ·  груз %d %%  ·  звёзд: %d из 3" % [_percent(gift_care),stars])

## A row of boxes on the ground, along the street, with its middle at the point of the house.
func _put_down(stop: Dictionary, count: int) -> void:
    var pile := Node3D.new()
    pile.position = _on_ground(stop["pile"])
    pile.rotation.y = stop["yaw"]-PI*0.5
    var gifts := EightArt.gifts(count,0.0) as MeshInstance3D
    var middle := gifts.get_aabb().get_center()
    gifts.position = -Vector3(middle.x,0.0,middle.z)
    pile.add_child(gifts)
    add_child(pile)
    if MobileQuality.light:
        MobileQuality.limit_range(gifts) # as `apply` did for the props that were there at the start
    piles.append(pile)

## Rounded down: 89.6 % is not yet the 90 of the third star.
func _percent(cargo: Care) -> int:
    return floori(cargo.integrity)

func _flat(v: Vector3) -> Vector2:
    return Vector2(v.x,v.z)

func _on_ground(p: Vector2, lift := 0.0) -> Vector3:
    return Vector3(p.x,course.sample(p.x,p.y)+lift,p.y)

## Amber outline on the ground and a sign on the right of the way in, both without collision.
func _build_zone(center: Vector2, yaw: float, size: Vector2, caption: String, lift: float) -> void:
    var zone := Node3D.new()
    zone.position = _on_ground(center)
    add_child(zone)
    zone.add_child(_outline(zone.position,Routes.corners(center,yaw,size),lift))
    var spot := center+Vector2(-size.x*0.5-2.6,0.0).rotated(-yaw)
    var stand := Node3D.new()
    stand.position = _on_ground(spot)-zone.position
    stand.rotation.y = yaw
    zone.add_child(stand)
    for x: float in [-1.3,1.3]:
        _box(stand,Vector3(0.10,1.75,0.10),Vector3(x,0.87,0.0),POST)
    _box(stand,Vector3(3.6,0.62,0.10),Vector3(0.0,1.68,0.0),PANEL)
    for side: float in [-1.0,1.0]:
        var words := Label3D.new()
        words.text = caption
        words.font_size = 44
        words.pixel_size = minf(0.0075,3.3/ThemeDB.fallback_font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,44).x)
        words.outline_size = 3
        words.modulate = AMBER
        words.position = Vector3(0.0,1.68,side*0.06)
        words.rotation.y = 0.0 if side>0.0 else PI
        words.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        stand.add_child(words)

## One flat ribbon around the zone, in steps of up to 1 m so that it follows the ground.
func _outline(origin: Vector3, ring: PackedVector2Array, lift: float) -> MeshInstance3D:
    var tool := SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    tool.set_normal(Vector3.UP)
    for i in ring.size():
        var along := (ring[(i+1)%ring.size()]-ring[i]).normalized()
        var from := ring[i]-along*PAINT_WIDTH*0.5
        var length := ring[i].distance_to(ring[(i+1)%ring.size()])+PAINT_WIDTH
        var side := along.orthogonal()*PAINT_WIDTH*0.5
        var steps := ceili(length)
        for j in steps:
            var a := from+along*length*j/steps
            var b := from+along*length*(j+1)/steps
            for p: Vector2 in [a-side,a+side,b+side,a-side,b+side,b-side]:
                tool.add_vertex(_on_ground(p,lift)-origin)
    var paint := MeshInstance3D.new()
    paint.mesh = tool.commit()
    paint.material_override = _material(PAINT,BaseMaterial3D.CULL_DISABLED)
    paint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    return paint

func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> void:
    var part := MeshInstance3D.new()
    var cube := BoxMesh.new()
    cube.size = size
    part.mesh = cube
    part.material_override = _material(color)
    part.position = at
    parent.add_child(part)

## All parts that look the same share one material.
func _material(color: Color, cull := BaseMaterial3D.CULL_BACK) -> StandardMaterial3D:
    var look := [color,cull]
    if not _materials.has(look):
        var material := StandardMaterial3D.new()
        material.albedo_color = color
        material.roughness = 0.9
        material.cull_mode = cull
        _materials[look] = material
    return _materials[look]
