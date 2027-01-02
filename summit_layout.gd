extends RefCounted
## The big rock over the mountain hangar and the road with four hairpins to its top. The shape is baked by
## tools/bake_summit.gd: the height of the world, the drawn faces, the colliders and the map all read the same file.
const Data = preload("res://summit_rock.gd")
const ROCK: Data = preload("res://art/summit/rock.res")
const Hangar = preload("res://mountain_hangar_layout.gd")
const FLOOR := Hangar.FLOOR_TOP            # of the hangar at the foot, the zero of all heights here
const TOP := Vector2(592.0,412.0)
const TOP_RADIUS := 21.0
const TOP_Y := FLOOR+70.0
const POI := {"id":"summit","name":"Вершина","map_name":"Вершина","x":592.0,"z":412.0,"radius":21.0,"color":Color("#f0d9a8"),"hint":"Каменный гребень над ангаром · четыре поворота, 12 %"}
const SIGN := Vector2(603.5,400.5)         # beside the crags, one reads it on the way in
const SIGN_FACES := Vector2(-0.86,0.51)
const CAIRN := Vector2(607.5,407.0)
const BOUNDS := Rect2(440.0,236.0,262.0,314.0) # nothing of the rock lies outside
const FAR_MIDDLE := Vector3(566.0,64.0,398.0)  # of the coarse body that is seen from afar
const VIEW := 140.0                        # metres that one sees on the ground
const CELL := 4                            # metres, side of the squares in the lists of the faces
## Under the rock: the hall of the hangar and the stone round it, as it was before there was a road over it.
const HALL := Rect2(478.2,332.4,27.4,17.2)
const HALL_HEIGHT := 6.9                   # metres, lower than its vault
const YARD := Rect2(440.0,305.0,52.0,72.0) # before the gate: the outline goes round it, but there is no rock on it
## Where the eye may be while only the first chunk of the rock is drawn, and in the hall. Change it, bake again.
const BEFORE_GATE := AABB(Vector3(400.0,20.0,318.0),Vector3(78.4,33.0,46.0))

## The height of the world with the rock on it. `land` is the height without it. Over the hall it is the floor of the
## hall, unless one asks from above for the rock.
static func height(x: float,z: float,land: float,from_above := false) -> float:
    if not BOUNDS.has_point(Vector2(x,z)) or HALL.has_point(Vector2(x,z)) and not from_above: return land
    var column := floori((x-ROCK.corner.x)/CELL)
    var square := floori((z-ROCK.corner.y)/CELL)*ROCK.across+column
    if column<0 or column>=ROCK.across or square<0 or square>=ROCK.starts.size()-1: return land
    var best := land
    for i in range(ROCK.starts[square],ROCK.starts[square+1]):
        var t := ROCK.listed[i]
        var a := ROCK.faces[t]
        var b := ROCK.faces[t+1]
        var c := ROCK.faces[t+2]
        var d := (b.z-c.z)*(a.x-c.x)+(c.x-b.x)*(a.z-c.z)
        if absf(d)<0.000001: continue
        var u := ((b.z-c.z)*(x-c.x)+(c.x-b.x)*(z-c.z))/d
        var v := ((c.z-a.z)*(x-c.x)+(a.x-c.x)*(z-c.z))/d
        if u>-0.0001 and v>-0.0001 and u+v<1.0001: best = maxf(best,a.y*u+b.y*v+c.y*(1.0-u-v))
    return best

## The way up at metre `i` of the road.
static func heading(i: int) -> Vector2:
    var a := ROCK.road[maxi(i-1,0)]
    var b := ROCK.road[mini(i+1,ROCK.road.size()-1)]
    return Vector2(b.x-a.x,b.z-a.z).normalized()

## The place `off` metres to the right of the way up there.
static func beside(i: int,off: float) -> Vector2:
    var way := heading(i)
    return Vector2(ROCK.road[i].x,ROCK.road[i].z)+Vector2(-way.y,way.x)*off

## The hairpins: first and last metre, side 1 to the right on the way up.
static func turns() -> Array[Dictionary]:
    var found: Array[Dictionary] = []
    var i := 0
    while i<ROCK.road.size():
        if ROCK.half[i]<ROCK_WIDE:
            i += 1
            continue
        var first := i
        while ROCK.half[i]>=ROCK_WIDE: i += 1
        found.append({"first":first,"last":i,"side":signf(heading(first).cross(heading((first+i)/2)))})
    return found
const ROCK_WIDE := 5.7                     # half of the road, metres: it is a hairpin there

## Metres from the edge of the road, less than 0 on it, and the metre of the way where that is. Far away 99.
static func road_gap(p: Vector2) -> Vector2:
    var found := Vector2(99.0,-1.0)
    var column := floori((p.x-ROCK.corner.x)/CELL)
    if column<0 or column>=ROCK.across or not BOUNDS.has_point(p): return found
    var square := floori((p.y-ROCK.corner.y)/CELL)*ROCK.across+column
    if square<0 or square>=ROCK.road_at.size() or ROCK.road_at[square]<0: return found
    for i in range(maxi(ROCK.road_at[square]-4,0),mini(ROCK.road_at[square]+5,ROCK.road.size())):
        var gap := p.distance_to(Vector2(ROCK.road[i].x,ROCK.road[i].z))-ROCK.half[i]
        if gap<found.x: found = Vector2(gap,i)
    return found

## Whether the van neither slides nor rolls. Asked only near the rock: there a van that falls comes onto its wheels now
## and then, and R must not bring it back to such a place.
static func calm(body: RigidBody3D) -> bool:
    var p := body.global_position
    if not BOUNDS.has_point(Vector2(p.x,p.z)): return true
    var up := body.global_basis.y
    var turning := body.angular_velocity
    return up.y>0.94 and (turning-up*turning.dot(up)).length()<0.8 and absf(body.linear_velocity.y)<1.8

## Whether R may bring a van back to `p`, where the height without the rock is `land`: near the rock only to the road, the
## top, the hall and the open ground at the foot. From a ledge it could not drive on.
static func may_return(p: Vector3,land: float) -> bool:
    var at := Vector2(p.x,p.z)
    if not BOUNDS.has_point(at) or road_gap(at).x<-1.2 or at.distance_to(TOP)<TOP_RADIUS-2.0: return true
    return height(p.x,p.z,land,p.y>FLOOR+HALL_HEIGHT)==land

## The rock, its road and the road on the grass before it: nothing grows here.
static func footprint(p: Vector2) -> bool:
    return BOUNDS.has_point(p) and (Geometry2D.is_point_in_polygon(p,ROCK.outline) or road_gap(p).x<0.6)

## Whether the rock lies on the ground at `p` and on all of its faces round it: they are up to 11 m long and 5 m deep, and
## the first 6 m of the rock lie hardly higher than the ground.
static func buries(p: Vector2) -> bool:
    if not BOUNDS.has_point(p) or YARD.has_point(p) or HALL.grow(12.0).has_point(p): return false
    for side: Vector2 in [Vector2(-18,-12),Vector2(18,-12),Vector2(18,12),Vector2(-18,12)]:
        if not Geometry2D.is_point_in_polygon(p+side,ROCK.outline): return false
    return true

## No trees and no stones of the open land: on the rock, at its foot and where the camera looks from the road.
static func keep_clear(p: Vector2) -> bool:
    if not BOUNDS.grow(8.0).has_point(p): return false
    if footprint(p) or road_gap(p).x<7.0: return true
    for i in ROCK.outline.size():
        if p.distance_to(Geometry2D.get_closest_point_to_segment(p,ROCK.outline[i],ROCK.outline[(i+1)%ROCK.outline.size()]))<6.0: return true
    return false

## Gravel where the road leaves the apron of the hangar.
static func tint(p: Vector2,c: Color) -> Color:
    if p.x<BOUNDS.position.x: return c
    var gap := road_gap(p)
    if gap.x>2.0: return c
    return c.lerp(gravel(p),0.92*(1.0-smoothstep(0.2,2.0,gap.x)))

static func gravel(p: Vector2) -> Color:
    var fleck := 0.18*sin(p.x*1.04+p.y*.23)+0.13*sin(p.x*.62-p.y*.94)
    return Color("#837c6a").lerp(Color("#b0a994"),0.50+fleck)

## How far the camera at `eye` sees: on the way up it grows from that of the ground to `farthest`, that of a flight.
static func view_far(eye: Vector3,farthest: float) -> float:
    var p := Vector2(eye.x,eye.z)
    var beside := p.distance_to(p.clamp(BOUNDS.position,BOUNDS.end))
    return lerpf(VIEW,farthest,smoothstep(4.0,26.0,eye.y-FLOOR)*(1.0-smoothstep(0.0,30.0,beside)))

## From here the wall over the gate covers all of the rock but its first chunk.
static func before_gate(eye: Vector3) -> bool:
    return BEFORE_GATE.has_point(eye) or eye.y<FLOOR+HALL_HEIGHT and HALL.has_point(Vector2(eye.x,eye.z))

## The line of the road for the map, from the fork before the hangar.
static func path() -> PackedVector2Array:
    var line := PackedVector2Array([Vector2(443,341)])
    for i in range(0,ROCK.road.size(),6): line.append(Vector2(ROCK.road[i].x,ROCK.road[i].z))
    line.append(TOP)
    return line
