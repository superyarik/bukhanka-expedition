extends Node3D
## The shark passengers of the bus: a pool of light sharks and their movement. No rules here: the owner says who
## waits where, who goes where and when. Add the node to the world at the origin, then call setup() once.
##
## A shark is the Dictionary {"to": stop, "size": scale, "color": index in Routes.PALETTE}. The pool reads only
## "size" and "color"; seated() gives the same Dictionary back.
## A place is the index in the array given to show_queue(); it does not change when others leave the queue.
## A seat is an index in Routes.SEATS. A spot is a point on the ground, in the world:
## take its height from the drawn ground, see ground_of() in bus_stop_art.gd.
##
## setup(body: Node3D) -> void       `body` is the ArtBody of the van: seated sharks are its children.
## show_queue(sharks: Array, spots: Array, yaw: float) -> void
##                                   shark i waits at spots[i]; `yaw` is that of the stop. Replaces the old queue.
## hide_queue() -> void              those who wait shrink and go back to the pool; the ones on their way go on.
## board(place: int, seat: int, delay := 0.0) -> bool
##                                   from the queue to the seat, starting in `delay` seconds and taking TRIP.
##                                   False, and no change, if nobody waits there or the seat is taken. A seat is
##                                   free as soon as alight() is called for it: start the next one STEP later.
## alight(seat: int, spot: Vector3, delay := 0.0) -> bool
##                                   from the seat to the spot; there the shark stands for STAND seconds, shrinks
##                                   and goes back to the pool. False if nobody sits there.
## exit_point(stop: Dictionary, index: int) -> Vector2
##                                   static: x and z of the spot for the shark number 0…2 that gets out.
## moving() -> bool                  somebody is on the way in or out, or will start after a delay.
##                                   The one that stands at the sign after getting out does not count.
## finish() -> void                  everything ends now: those on the way in sit, those on the way out and those
##                                   that stand at the sign or shrink are back in the pool. The queue stays.
## seated() -> Dictionary            seat -> shark, in the order of the seats; without those on their way.
## clear_riders() -> void            the same as finish(), but the seated are gone too. The queue stays.
## bump() -> void                    the seated are thrown up once.
## step(dt: float, car: Node3D) -> void
##                                   once per physics frame, always; `car` is the van (a RigidBody3D leans them).
## visible_count() -> int            sharks that are shown, seated ones too.
## triangles() -> int                of the body mesh of one shark.
##
## Two rules for the owner:
## - call finish() before a teleport of the van: a shark on its way would be stretched between the old spot and the
##   new place of the van;
## - call clear_riders() before the pool is freed: the seated are children of `body` and would stay there.
##
## One stop at a time: 3 seated, 3 that have got out and a queue of 4 are the whole pool. A shark that finds no
## free one in the pool is not shown.
const Routes := preload("res://bus_routes.gd")
const MODEL := preload("res://art/plush_shark_light.glb")
enum State {FREE,WAITING,BOARDING,SEATED,ALIGHTING,STANDING}
const POOL := 10
const MAX_TRIANGLES := 2000
const REACH := 90.0 # m, no farther are they drawn
const REACH_MARGIN := 5.0
const TRIP := 1.1 # s from the spot to the seat or back
const STEP := 0.45 # s between two sharks, for the owner
const STAND := 2.7 # s at the sign after getting out
const SHRINK := 0.38 # s, the end of STAND
# Around the neck, where that of the taxi shark is, but outside the body all the way round: it names the stop.
const RIBBON_AT := Vector3(-0.165,0.022,0.0)
const RIBBON_SCALE := Vector3(0.94,1.5,1.13)
const LIFT := 0.26 # m from the ground to the centre of a shark that stands
const SWAY := 0.06
const ROLL := 0.07
const ALERT := 30.0 # m: the queue turns to the bus
const CALM := 33.0 # m: and back to the road
const HOPS := 2
const HOP_TIME := 0.34
const HOP_HEIGHT := 0.18
const TURN := 7.0 # 1/s
# The way through the door in the frame of the body. Before it is the spot, after it is the seat.
const DOORSTEP := Vector3(1.48,0.08,0.23)
const DOORWAY := Vector3(0.90,0.77,0.24)
const INSIDE := Vector3(0.47,0.95,0.30)
# To the front seat only: over its back (its top is at 1.343) and under the ceiling (1.507). A shark of the size of
# that seat is 23 cm high with the fin, the gap is 16 cm: the fin clears the ceiling, the belly brushes the seat.
const OVER_BACK := Vector3(0.48,1.33,-1.05)
const WALK_HOP := 0.13
const WALK_ROLL := 0.09
const RIDE_SWAY := 0.013
const LEAN := 0.10 # rad for 1 rad/s
const LEAN_MAX := 0.18
const BUMP_TIME := 0.25
# The way out ends on the road side of the sign, off the queue and the bench.
const EXIT_SIDE := 0.8 # m from the line of the queue to the road
const EXIT_FORWARD := 0.9 # m between two spots, from the sign forward along the road

class Shark extends Node3D:
    var coat: MeshInstance3D
    var ribbon: MeshInstance3D
    var state := State.FREE
    var record := {}
    var place := -1 # in the queue
    var seat := -1
    var phase := 0.0
    var spot := Vector3.ZERO # the centre of the shark where it stands
    var rest := 0.0 # yaw towards the road
    var alert := false
    var hop_clock := HOP_TIME*HOPS # s since the first hop began; no hops from here on
    var clock := 0.0 # s in this state; negative is a delay
    var walk_from := Vector3.ZERO # the outer end of the walk
    var walk_yaw := 0.0
    var walk_roll := 0.0 # at the start of the way in
    var walk_seat := Vector3.ZERO # the inner end of the walk, in the frame of the body
    var lean := 0.0 # in a turn, on the seat

    func enter(next: State, delay := 0.0) -> void:
        state = next
        clock = -delay

var sharks: Array[Shark] = []
var _body: Node3D
var _time := 0.0
var _bump := BUMP_TIME

static var _coat_material: StandardMaterial3D
static var _ribbon_mesh: TorusMesh
static var _ribbon_materials: Array[StandardMaterial3D] = []

func setup(body: Node3D) -> void:
    _body = body
    _make_shared()
    var model := MODEL.instantiate()
    var mesh: Mesh = (model.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D).mesh
    model.free()
    for i in POOL:
        var shark := Shark.new()
        shark.name = "BusShark%d" % i
        shark.phase = i*1.7
        shark.coat = _piece(shark,mesh,_coat_material)
        shark.ribbon = _piece(shark,_ribbon_mesh,_ribbon_materials[0])
        shark.ribbon.rotation.z = PI*0.5
        shark.ribbon.position = RIBBON_AT
        shark.ribbon.scale = RIBBON_SCALE
        shark.hide()
        add_child(shark)
        sharks.append(shark)

static func _make_shared() -> void:
    if _coat_material!=null:
        return
    _coat_material = StandardMaterial3D.new()
    _coat_material.vertex_color_use_as_albedo = true
    _coat_material.vertex_color_is_srgb = true
    _coat_material.roughness = 0.94
    _coat_material.cull_mode = BaseMaterial3D.CULL_DISABLED
    _ribbon_mesh = TorusMesh.new()
    _ribbon_mesh.inner_radius = 0.14
    _ribbon_mesh.outer_radius = 0.176
    _ribbon_mesh.rings = 16
    _ribbon_mesh.ring_segments = 8
    for color in Routes.PALETTE:
        var material := StandardMaterial3D.new()
        material.albedo_color = color
        material.roughness = 0.77
        _ribbon_materials.append(material)

static func _piece(shark: Shark, mesh: Mesh, material: Material) -> MeshInstance3D:
    var piece := MeshInstance3D.new()
    piece.mesh = mesh
    piece.material_override = material
    piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    piece.visibility_range_end = REACH
    piece.visibility_range_end_margin = REACH_MARGIN
    shark.add_child(piece)
    return piece

static func exit_point(stop: Dictionary, index: int) -> Vector2:
    return Routes.queue_point(stop,0)-Routes.side(stop)*EXIT_SIDE-Vector2(sin(stop.yaw),cos(stop.yaw))*EXIT_FORWARD*(index+1)

func show_queue(queue: Array, spots: Array, yaw: float) -> void:
    for shark in sharks:
        if shark.state==State.WAITING:
            _release(shark)
    for i in queue.size():
        var shark := _find(State.FREE)
        if shark==null:
            return
        shark.record = queue[i]
        shark.place = i
        shark.spot = spots[i]+Vector3.UP*LIFT
        shark.rest = yaw # the nose of the model is -X: with this yaw it looks at the road
        shark.alert = false
        shark.hop_clock = HOP_TIME*HOPS
        shark.ribbon.material_override = _ribbon_materials[shark.record.color]
        shark.scale = Vector3.ONE*shark.record.size
        shark.rotation = Vector3(0.0,shark.rest,0.0)
        shark.enter(State.WAITING)
        _stand(shark)
        shark.show()

func hide_queue() -> void:
    for shark in sharks:
        if shark.state==State.WAITING:
            shark.enter(State.STANDING,SHRINK-STAND) # only the end of it: the shrinking

func board(place: int, seat: int, delay := 0.0) -> bool:
    var shark := _find(State.WAITING,"place",place)
    if shark==null or seat<0 or seat>=Routes.SEATS.size() or _find(State.SEATED,"seat",seat)!=null or _find(State.BOARDING,"seat",seat)!=null:
        return false
    shark.seat = seat
    shark.walk_seat = Routes.SEATS[seat]
    shark.lean = 0.0
    shark.enter(State.BOARDING,delay)
    _start_boarding(shark)
    return true

func alight(seat: int, spot: Vector3, delay := 0.0) -> bool:
    var shark := _find(State.SEATED,"seat",seat)
    if shark==null:
        return false
    shark.spot = spot+Vector3.UP*LIFT
    shark.walk_from = shark.spot
    shark.enter(State.ALIGHTING,delay)
    return true

func moving() -> bool:
    return sharks.any(func(shark: Shark) -> bool: return shark.state==State.BOARDING or shark.state==State.ALIGHTING)

func finish() -> void:
    for shark in sharks:
        match shark.state:
            State.BOARDING:
                _sit(shark)
            State.ALIGHTING,State.STANDING:
                _release(shark)

func seated() -> Dictionary:
    var riders := {}
    for seat in Routes.SEATS.size():
        var shark := _find(State.SEATED,"seat",seat)
        if shark!=null:
            riders[seat] = shark.record
    return riders

func clear_riders() -> void:
    for shark in sharks:
        if shark.state!=State.FREE and shark.state!=State.WAITING:
            _release(shark)

func bump() -> void:
    _bump = 0.0

func visible_count() -> int:
    return sharks.filter(func(shark: Shark) -> bool: return shark.visible).size()

func triangles() -> int:
    return sharks[0].coat.mesh.get_faces().size()/3

func step(dt: float, car: Node3D) -> void:
    _time += dt
    _bump = minf(_bump+dt,BUMP_TIME)
    for shark in sharks:
        if shark.state==State.FREE:
            continue
        shark.clock += dt
        match shark.state:
            State.WAITING:
                _look_out(shark,dt,car)
                _stand(shark)
            State.STANDING:
                _stand(shark)
                shark.scale = Vector3.ONE*maxf(shark.record.size*smoothstep(0.0,SHRINK,STAND-shark.clock),0.001)
                if shark.clock>=STAND:
                    _release(shark)
            State.BOARDING:
                if shark.clock<0.0:
                    _look_out(shark,dt,car)
                    _stand(shark)
                    _start_boarding(shark)
                elif shark.clock>=TRIP:
                    _sit(shark)
                else:
                    _walk(shark,smoothstep(0.0,TRIP,shark.clock),dt)
            State.ALIGHTING:
                if shark.clock<0.0:
                    _ride(shark,dt,car)
                    continue
                if shark.get_parent()!=self:
                    shark.walk_seat = shark.position # with the sway: no jump at the start
                    shark.reparent(self,true)
                    shark.walk_yaw = shark.global_rotation.y
                if shark.clock>=TRIP:
                    shark.enter(State.STANDING)
                    shark.hop_clock = HOP_TIME*HOPS # it may have got in between two hops
                    shark.rotation = Vector3(0.0,shark.walk_yaw,0.0)
                    _stand(shark)
                else:
                    _walk(shark,1.0-smoothstep(0.0,TRIP,shark.clock),dt)
            State.SEATED:
                _ride(shark,dt,car)

func _find(state: State, field := "", value := -1) -> Shark:
    for shark in sharks:
        if shark.state==state and (field=="" or shark.get(field)==value):
            return shark
    return null

func _release(shark: Shark) -> void:
    if shark.get_parent()!=self:
        shark.reparent(self,false)
    shark.enter(State.FREE)
    shark.place = -1
    shark.seat = -1
    shark.hide()

func _sit(shark: Shark) -> void:
    if shark.get_parent()!=_body:
        shark.reparent(_body,false)
    shark.transform = Transform3D(Basis.from_euler(Routes.SEAT_TURNS[shark.seat]).scaled(Vector3.ONE*_seat_size(shark)),Routes.SEATS[shark.seat])
    shark.lean = 0.0
    shark.place = -1
    shark.alert = false
    shark.enter(State.SEATED)

func _start_boarding(shark: Shark) -> void:
    shark.walk_from = shark.position
    shark.walk_yaw = shark.rotation.y
    shark.walk_roll = shark.rotation.z

## Swaying on the spot, and the two hops of the one that has seen the bus.
func _stand(shark: Shark) -> void:
    var wave := _time+shark.phase
    shark.position = shark.spot+Vector3.UP*SWAY*sin(wave*2.9)
    shark.rotation.z = ROLL*sin(wave*2.0)
    if shark.hop_clock<HOP_TIME*HOPS:
        shark.position.y += HOP_HEIGHT*absf(sin(PI*maxf(shark.hop_clock,0.0)/HOP_TIME))

## Nearer than ALERT the shark turns to the bus and hops; farther than CALM it looks at the road again.
func _look_out(shark: Shark, dt: float, car: Node3D) -> void:
    var way := car.global_position-shark.spot
    var distance := Vector2(way.x,way.z).length()
    shark.hop_clock += dt
    if not shark.alert and distance<ALERT:
        shark.alert = true
        shark.hop_clock = -shark.place*0.1 # one after another
    elif shark.alert and distance>CALM:
        shark.alert = false
    var goal := _facing(way) if shark.alert and distance>1.0 else shark.rest
    shark.rotation.y = lerp_angle(shark.rotation.y,goal,1.0-exp(-TURN*dt))

static func _facing(way: Vector3) -> float:
    return atan2(way.z,-way.x)

static func _seat_size(shark: Shark) -> float:
    return minf(shark.record.size,Routes.SEAT_SIZES[shark.seat])

static func _seat_turn(shark: Shark) -> Basis:
    return Basis(Vector3.BACK,shark.lean)*Basis.from_euler(Routes.SEAT_TURNS[shark.seat])

## `t` is 0 at the spot and 1 at the seat. The van may still settle on its springs, so the points follow it.
func _walk(shark: Shark, t: float, dt: float) -> void:
    var points: Array[Vector3] = [shark.walk_from,_body.to_global(DOORSTEP),_body.to_global(DOORWAY),
        _body.to_global(INSIDE)]
    var front := Routes.SEATS[shark.seat].z<OVER_BACK.z
    if front:
        points.append(_body.to_global(OVER_BACK))
    points.append(_body.to_global(shark.walk_seat))
    var along := t*(points.size()-1)
    var leg := mini(floori(along),points.size()-2)
    var last := points.size()-2.0 # where the last leg begins
    var hop := WALK_HOP*sin(t*PI)*pow(sin(t*PI*7.0),2.0)
    if front: # no hops under the ceiling: they fade out on the leg to INSIDE
        hop *= 1.0-smoothstep(last-2.0,last-1.0,along)
    var way := points[leg+1]-points[leg]
    if shark.state==State.ALIGHTING:
        way = -way
    shark.walk_yaw = lerp_angle(shark.walk_yaw,_facing(way),1.0-exp(-20.0*dt))
    var roll := WALK_ROLL*sin(t*TAU*3.0)*sin(t*PI)
    if shark.state==State.BOARDING:
        roll += shark.walk_roll*(1.0-smoothstep(0.0,1.0,along))
    var upright := Basis(Vector3.UP,shark.walk_yaw)*Basis(Vector3.BACK,roll)
    var sitting := _body.global_basis.orthonormalized()*_seat_turn(shark)
    var pose := upright.slerp(sitting,smoothstep(last,last+1.0,along))
    var size := lerpf(shark.record.size,_seat_size(shark),smoothstep(last-1.0,last,along)) # before the ceiling
    shark.global_transform = Transform3D(pose.scaled(Vector3.ONE*size),points[leg].lerp(points[leg+1],along-leg)+Vector3.UP*hop)

func _ride(shark: Shark, dt: float, car: Node3D) -> void:
    var up := RIDE_SWAY*sin((_time+shark.phase)*3.4)+Routes.SEAT_BUMPS[shark.seat]*sin(PI*_bump/BUMP_TIME)
    var turn := (car as RigidBody3D).angular_velocity.y if car is RigidBody3D else 0.0
    # To the outer side of the turn, about the length of the van: a nod would push the front one into its seat.
    shark.lean = lerpf(shark.lean,clampf(-turn*LEAN,-LEAN_MAX,LEAN_MAX),minf(1.0,dt*7.0))
    shark.transform = Transform3D(_seat_turn(shark).scaled(Vector3.ONE*_seat_size(shark)),Routes.SEATS[shark.seat]+Vector3.UP*up)
