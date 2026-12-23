extends Node3D
## Optional cargo hauls, graded by care and not by time. Coupling a trailer starts its haul; standing in the
## unloading zone delivers it. This node paints the zones, follows the integrity of every cargo, keeps the stars
## in the logbook and words the messages. It only observes, except that a delivered trailer goes back to its bay.
const Care = preload("res://cargo_care.gd")
const Routes = preload("res://haul_routes.gd")
const HOLD := 1.5 # s of standing in the zone
const STOP_SPEED := 0.3
const RETURN_DISTANCE := 120.0 # m from the vehicle to a delivered trailer
const MAX_STARS := 15 # five hauls, three stars each
const AMBER := Color("#e6bc7e")
const PAINT := Color("#b87f42") # in the sun it looks #ffd487, like the diamond of the goal on the map
const PANEL := Color("#303e43")
const POST := Color("#626966")
const PAINT_WIDTH := 0.22
const PAINT_LIFT := 0.05 # m above the ground

enum State {HOME,ON_WAY,DELIVERED}

## One trailer with its cargo. The integrity stays with it until it is home again.
class TrailerHaul:
    var route: Dictionary
    var trailer: RigidBody3D
    var care := Care.new()
    var state := State.HOME

var improved := false # a new record; the game reads and clears it
var course: Node3D
var car: Vehicle
var rig: Node
var book
var notices # notice_queue.gd, shared with the trials
var _touch := false
var _hauls: Array[TrailerHaul] = []
var _coupled: TrailerHaul # behind the vehicle now
var _still := 0.0 # s of standing in the zone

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
        _build_zone(route["center"],route["yaw"],Routes.ZONE_SIZE,"ВЫГРУЗКА · "+route["title"].to_upper())

## Once per physics frame. Outside free roam everything waits as it is; a trailer cannot fly, so a flight changes
## nothing for it.
func step(dt: float, eligible: bool, _airborne: bool) -> void:
    _couple(_haul_of(rig.attached) if eligible else null)
    if not eligible:
        return
    for haul in _hauls:
        if haul!=_coupled:
            _step_parked(haul)
    if _coupled!=null and _coupled.state==State.ON_WAY:
        _step_towed(dt,_coupled)

## The game calls this before a recovery moves the vehicle: the cargo pays for it, except in its own bay, where it
## is whole again as soon as the trailer is uncoupled.
func rescued() -> void:
    if not _under_way() or rig.at_home(_coupled.trailer):
        return
    _coupled.care.penalize(Care.RESCUE)
    notices.hold(notices.MESSAGE_TIME) # the game says something about the recovery itself
    notices.push("Груз пострадал: −%d %%" % roundi(Care.RESCUE))

## Line under the messages while a cargo is on its way, or "".
func hud() -> String:
    if not _under_way():
        return ""
    var left := _flat(_coupled.trailer.global_position).distance_to(_coupled.route["center"])
    return "ГРУЗ %d %%  ·  %s  %d м" % [_percent(_coupled.care),_coupled.route["to"],roundi(left)]

## Where the cargo goes, as x and z, or null.
func target() -> Variant:
    return _coupled.route["center"] if _under_way() else null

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
        rows.append(["%s → %s" % [haul.route["title"],haul.route["to"]],_stars(haul.route["id"])])
    return rows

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
        notices.push(_call(haul))
        if haul.route.has("hint"):
            notices.push(haul.route["hint"])

## The texts of the start have no sense once the haul is off or over.
func _take_back(haul: TrailerHaul) -> void:
    notices.withdraw(_call(haul))
    notices.withdraw(haul.route.get("hint",""))

func _call(haul: TrailerHaul) -> String:
    return "Рейс: %s → %s  ·  %s" % [haul.route["title"],haul.route["to"],"цель — на карте" if _touch else "K — карта"]

func _step_towed(dt: float, haul: TrailerHaul) -> void:
    var trailer := haul.trailer
    haul.care.step(dt,trailer.linear_velocity,trailer.global_basis.y)
    # The origin of a trailer is the centre of its axle.
    var inside := Routes.inside(haul.route["center"],haul.route["yaw"],Routes.ZONE_SIZE,_flat(trailer.global_position))
    _still = _still+dt if inside and car.linear_velocity.length()<STOP_SPEED else 0.0
    if _still<HOLD:
        return
    haul.state = State.DELIVERED
    _take_back(haul)
    var stars := Care.stars(haul.care.integrity,false)
    improved = book.submit("haul/"+haul.route["id"],stars) or improved
    notices.push("Доставлено: %s  ·  груз %d %%  ·  звёзд: %d из 3" % [haul.route["title"],_percent(haul.care),stars])

## A trailer that is not coupled: whole again in its bay, and brought there after a delivery once the player has
## left it behind.
func _step_parked(haul: TrailerHaul) -> void:
    if haul.state==State.DELIVERED and not rig.at_home(haul.trailer):
        if haul.trailer.global_position.distance_to(car.global_position)<=RETURN_DISTANCE or not rig.home_free(haul.trailer):
            return
        rig.park_home(haul.trailer)
        notices.push(haul.route["returned"])
    if haul.state!=State.HOME and rig.at_home(haul.trailer):
        haul.state = State.HOME
        haul.care.reset()

## Rounded down: 89.6 % is not yet the 90 of the third star.
func _percent(cargo: Care) -> int:
    return floori(cargo.integrity)

func _flat(v: Vector3) -> Vector2:
    return Vector2(v.x,v.z)

func _on_ground(p: Vector2, lift := 0.0) -> Vector3:
    return Vector3(p.x,course.sample(p.x,p.y)+lift,p.y)

## Amber outline on the ground and a sign on the right of the way in, both without collision.
func _build_zone(center: Vector2, yaw: float, size: Vector2, caption: String) -> void:
    var zone := Node3D.new()
    zone.position = _on_ground(center)
    add_child(zone)
    zone.add_child(_outline(zone.position,Routes.corners(center,yaw,size)))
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
func _outline(origin: Vector3, ring: PackedVector2Array) -> MeshInstance3D:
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
                tool.add_vertex(_on_ground(p,PAINT_LIFT)-origin)
    var paint := MeshInstance3D.new()
    paint.mesh = tool.commit()
    var material := _material(PAINT)
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    paint.material_override = material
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

func _material(color: Color) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 0.9
    return material
