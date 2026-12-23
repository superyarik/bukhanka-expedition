extends RefCounted
## Cargo haul routes: which trailer goes where, and where its unloading zone lies. Data and flat geometry only.
## `yaw` turns a zone like a node of the scene: its long side runs along (sin yaw, cos yaw) in x and z, the way
## a vehicle is expected to drive in. `hint`, if a route has one, is said right after the call to the haul.
const ZONE_SIZE := Vector2(7.0,16.0) # across and along
const TRAILER_ROUTES: Array = [
    # The empty western yard, between the road and the rails.
    {"id":"moto","kind":0,"title":"Мотоцикл","place":"station","to":"Станция Тихая","center":Vector2(200.0,624.0),"yaw":-0.2,"returned":"Мотоцикл вернулся на полигон"},
    # The floor of the quarry, inside the last bend of the road down.
    {"id":"kart","kind":1,"title":"Кросскарт","place":"quarry","to":"Белый карьер","center":Vector2(-431.0,432.0),"yaw":2.8,"returned":"Кросскарт вернулся на полигон",
        # Both map roads over the rim are too steep for the van with a trailer; tests/haul_quarry.gd drives round them.
        "hint":"В карьер с прицепом — в объезд с юга, дороги через кромку круты"},
    # North bank. The road from the north turns to the ford at (468, 110); the zone lies straight ahead there.
    {"id":"boat","kind":2,"title":"Лодка","place":"ford","to":"Каменный брод","center":Vector2(490.0,90.0),"yaw":2.5,"returned":"Лодка вернулась на полигон"},
    # South of the drift pad, with the long side along its edge; the way in is from the ring road in the east.
    {"id":"car","kind":3,"title":"Спорткар","place":"drift","to":"Дрифт-полигон","center":Vector2(328.0,236.0),"yaw":-1.65,"returned":"Спорткар вернулся на полигон"}
]
const EDGE := 0.001 # m, so that the corners themselves are inside

static func inside(center: Vector2, yaw: float, size: Vector2, p: Vector2) -> bool:
    var local := (p-center).rotated(yaw)
    return absf(local.x)<=size.x*0.5+EDGE and absf(local.y)<=size.y*0.5+EDGE

## The four corners in order around the zone.
static func corners(center: Vector2, yaw: float, size: Vector2) -> PackedVector2Array:
    var ring := PackedVector2Array()
    for corner in [Vector2(-0.5,-0.5),Vector2(0.5,-0.5),Vector2(0.5,0.5),Vector2(-0.5,0.5)]:
        ring.append(center+(corner*size).rotated(-yaw))
    return ring
