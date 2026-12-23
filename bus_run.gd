extends RefCounted
## The rules of one bus lap, no scene: queues, seats, the order of the stops, skips and the result.
## A stop is an index 0…N-1 in the order of the route. A position counts from the start of the lap: 0 is the
## start, N is the same stop again and the end. A shark is {"to": stop, "size": scale}.
##
## prepare(stops, lap_seed)  fresh queues for the whole route; drops a running lap. Needed before every start.
## start(at) -> plan         begins a lap at the stop `at`: sharks only get in. {} if a lap runs, the queues
##                           are not fresh or there is no such stop.
## arrive(stop) -> plan      {"skipped": stops missed on the way, "out": seats that get out, in seat order,
##                           "in": sharks that get in, "left": how many found no seat, "final": the lap is over}.
##                           {} and no change if the stop is behind, no lap runs, or it is the start again
##                           before any other stop was served: that is not a lap.
##                           The sharks of "in" take the free seats in order, after the "out" ones have left.
## leaving(stop) -> int      how many would get out there now.
## cancel()                  ends the lap without a result.
## result(comfort)           after the final plan: {"stars", "comfort", "carried", "skipped", "counted"}, else {}.
##                           `comfort` is 0…100 before the price of the skips; the result has it after, whole %.
## stars(comfort, skipped, carried, stops)  `comfort` after the price of the skips, not rounded; `stops` of the route.
## Fields: active, next (a position), seats (a shark or null each), queues (by stop: the sharks that wait),
## carried (got out during the lap), skipped.
##
## The start stop is also the end: once another stop is served, arrive(at) means "skipped the rest, the lap is over".
const Routes := preload("res://bus_routes.gd")
const SKIP_COST := 10.0 # % of comfort for a stop
const SKIP_STOPS := 5 # a route needs that many stops to forgive one skip for two stars: a third of a lap is too much
const QUEUE_SHARES: Array[float] = [3.0,4.0,2.0] # queues of 1, 2 and 3 sharks
const MAX_RIDE := 3 # stops
const SIZE_MIN := 0.60
const SIZE_MAX := 0.70

var active := false
var next := 0
var seats: Array = []
var queues: Array[Array] = []
var carried := 0
var skipped := 0
var _start := 0
var _fresh := false # queues that no lap has used
var _finished := false
var _rng := RandomNumberGenerator.new()

func _init() -> void:
    _empty_seats()

func prepare(stops: int, lap_seed: int) -> void:
    cancel()
    _rng.seed = lap_seed
    queues.clear()
    for stop in stops:
        var queue := []
        for i in _rng.rand_weighted(PackedFloat32Array(QUEUE_SHARES))+1:
            queue.append({"to":(stop+_rng.randi_range(1,MAX_RIDE))%stops,"size":_rng.randf_range(SIZE_MIN,SIZE_MAX)})
        queues.append(queue)
    next = 0
    carried = 0
    skipped = 0
    _finished = false
    _fresh = true

func start(at: int) -> Dictionary:
    if active or not _fresh or at<0 or at>=queues.size():
        return {}
    active = true
    _fresh = false
    _start = at
    next = 1
    _shorten_rides()
    var boarding := _board(at)
    return {"skipped":0,"out":[],"in":boarding,"left":queues[at].size(),"final":false}

func arrive(stop: int) -> Dictionary:
    var position := _ahead(stop)
    if position==0:
        return {}
    var missed := position-next
    var out := _bound(position)
    for i: int in out:
        seats[i] = null
    carried += out.size()
    skipped += missed
    next = position+1
    if position==queues.size():
        active = false
        _finished = true
        return {"skipped":missed,"out":out,"in":[],"left":0,"final":true}
    var boarding := _board(stop)
    return {"skipped":missed,"out":out,"in":boarding,"left":queues[stop].size(),"final":false}

func leaving(stop: int) -> int:
    var position := _ahead(stop)
    return 0 if position==0 else _bound(position).size()

func cancel() -> void:
    active = false
    _fresh = false
    _finished = false
    _empty_seats()

func result(comfort: float) -> Dictionary:
    if not _finished:
        return {}
    var left := maxf(0.0,comfort-SKIP_COST*skipped)
    return {"stars":stars(left,skipped,carried,queues.size()),"comfort":floori(left),"carried":carried,"skipped":skipped,"counted":carried>0}

static func stars(comfort: float, skipped_stops: int, carried_sharks: int, stops: int) -> int:
    if carried_sharks<=0:
        return 0
    if comfort>=90.0 and skipped_stops==0:
        return 3
    var forgiven := 1 if stops>=SKIP_STOPS else 0
    return 2 if comfort>=70.0 and skipped_stops<=forgiven else 1

func _empty_seats() -> void:
    seats.resize(Routes.SEATS.size())
    seats.fill(null)

## 1…N; the start stop is N.
func _position(stop: int) -> int:
    return posmod(stop-_start-1,queues.size())+1

## The position of a stop that can still be served, or 0.
func _ahead(stop: int) -> int:
    if not active or stop<0 or stop>=queues.size():
        return 0
    var position := _position(stop)
    if position<next or (position==queues.size() and next==1): # behind, or back at the start without a lap
        return 0
    return position

## The queues are made before the start is known. A ride past the end of the lap is drawn again among those
## that fit, so all of them stay equally likely.
func _shorten_rides() -> void:
    var count := queues.size()
    for position in range(1,count):
        var stop := (_start+position)%count
        for shark: Dictionary in queues[stop]:
            if posmod(shark.to-stop-1,count)+1>count-position:
                shark.to = (stop+_rng.randi_range(1,count-position))%count

## The seats whose sharks get out at `position`: theirs, or one that was skipped.
func _bound(position: int) -> Array[int]:
    var out: Array[int] = []
    for i in seats.size():
        if seats[i]!=null and _position(seats[i].to)<=position:
            out.append(i)
    return out

func _board(stop: int) -> Array:
    var boarding := []
    for i in seats.size():
        if seats[i]==null and not queues[stop].is_empty():
            seats[i] = queues[stop].pop_front()
            boarding.append(seats[i])
    return boarding
