extends RefCounted
## Cargo haul routes: which trailer goes where, and where its unloading zone lies. Data and flat geometry only.
## `yaw` turns a zone like a node of the scene: its long side runs along (sin yaw, cos yaw) in x and z, the way
## a vehicle is expected to drive in.
const ZONE_SIZE := Vector2(7.0,16.0) # across and along
const TRAILER_ROUTES: Array = [
    # North bank. The road from the north turns to the ford at (468, 110); the zone lies straight ahead there.
    {"id":"boat","kind":2,"title":"Лодка","place":"ford","to":"Каменный брод","center":Vector2(490.0,90.0),"yaw":2.5,"returned":"Лодка вернулась на полигон"}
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
