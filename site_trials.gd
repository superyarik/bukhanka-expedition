extends Node
## Optional trials at the sites. Each trial is a small object without a scene; this node feeds them with
## the state of the game, keeps their records in the logbook and words the messages. It only observes.
const ClayTrial = preload("res://clay_trial.gd")
const DriftScore = preload("res://drift_score.gd")
const BayTrial = preload("res://bay_trial.gd")
const CardboardStreak = preload("res://cardboard_streak.gd")
const TrailerLayout = preload("res://trailer_layout.gd")
const MODE_NAMES: Array[String] = ["2H","4H","4L","4L+БЛОК"]
const MODE_SHORT: Array[String] = ["2H","4H","4L","БЛОК"] # for the narrow row of the logbook
const MAX_STARS := 12
const MESSAGE_TIME := 2.5 # s before the next message may replace the last one

var improved := false # a new record; the game reads and clears it
var book
var car: Vehicle
var drift: Node
var rig: Node
var town: Node
var clay := ClayTrial.new()
var slide := DriftScore.new()
var bay := BayTrial.new()
var streak := CardboardStreak.new()
var _messages: Array[String] = [] # wait here: the game shows one message at a time, a new one replaces it
var _hold := 0.0 # s until the next message may leave
var _bay_problem := BayTrial.Problem.NONE
var _bay_yaw := 0.0 # degrees
var _clay_prompt := "" # the last call to start; pointless once the van has left the start

func setup(book, car: Vehicle, drift: Node, rig: Node, town: Node) -> void:
    self.book = book
    self.car = car
    self.drift = drift
    self.rig = rig
    self.town = town

## Once per physics frame. Returns a message to show, or "". A take-off ends all attempts, only
## the streak in the town gives its result. Outside free roam it is saved silently, and the waiting messages
## go, because other texts belong there.
func step(dt: float, mode: int, eligible: bool, airborne: bool) -> String:
    if not eligible:
        cancel()
        _messages.clear()
    elif airborne:
        _cancel_driving()
    else:
        _step_clay(dt,mode)
        _step_drift(dt)
        _step_bay(dt)
    _step_streak(dt,eligible and not airborne,airborne)
    _hold = maxf(_hold-dt,0.0)
    if _messages.is_empty() or _hold>0.0:
        return ""
    _hold = MESSAGE_TIME
    return _messages.pop_front()

## Ends all attempts without a message; a streak in the town is saved. Results that wait in the queue stay.
func cancel() -> void:
    _cancel_driving()
    var houses := streak.finish()
    if houses>0:
        _submit("cardboard/streak",houses)

func _cancel_driving() -> void:
    _cancel_clay()
    slide.cancel()
    bay.cancel()
    _bay_problem = BayTrial.Problem.NONE

## Text for the hint line while an attempt needs one, or "".
func hud() -> String:
    if slide.sliding:
        return "ЗАНОС  %d" % slide.current+("  ·  выровняй машину" if slide.full() else "")
    if streak.count>0:
        return "КАРТОН  %d / %d" % [streak.count,town.HOUSES]
    return ""

## Why the trailer in the bay gets no result, for the hint line instead of the plain tow status, or "". The
## warning about a folded trailer is more urgent.
func bay_hint() -> String:
    if _bay_problem==BayTrial.Problem.NONE or (car.current_gear<0 and rig.reverse_blocked()):
        return ""
    match _bay_problem:
        BayTrial.Problem.SPENT:
            return "БОКС  ·  для новой попытки выедь метров на пять за конусы"
        BayTrial.Problem.CROOKED:
            return "БОКС  ·  прицеп под углом %d°, нужно до %d°" % [ceili(_bay_yaw),BayTrial.MAX_YAW]
        BayTrial.Problem.SIDE:
            return "БОКС  ·  прицеп у самой линии, подай к середине"
        BayTrial.Problem.SHALLOW:
            return "БОКС  ·  подай прицеп глубже"
        _:
            return "БОКС  ·  слишком глубоко, подай вперёд"

## Section of the logbook page: one row per trial.
func section() -> Dictionary:
    return {"title":"ИСПЫТАНИЯ","stars":total_stars(),"of":MAX_STARS,"rows":_rows()}

func total_stars() -> int:
    return _rows().reduce(func(sum: int, row: Array) -> int: return sum+row[1],0)

func _rows() -> Array:
    var rows := [[_clay_row(),_clay_stars()],[_drift_row(),_drift_stars()],[_bay_row(),_bay_stars()],[_streak_row(),_streak_stars()]]
    for row: Array in rows:
        row[1] = clampi(row[1],0,3) # the file may be edited by hand
    return rows

func _submit(key: String, value: float) -> bool:
    var better: bool = book.submit(key,value)
    improved = improved or better
    return better

## Words for a message when the trial has more stars than before, or "".
func _new_stars(before: int, now: int) -> String:
    return "  ·  звёзд: %d из 3" % now if now>before else ""

func _cancel_clay() -> void:
    clay.cancel()
    _messages.erase(_clay_prompt)

## Only the ordinary van: the 8x8 has no transfer case.
func _step_clay(dt: float, mode: int) -> void:
    if car.eight_by_eight_variant>=0:
        _cancel_clay()
        return
    var event := clay.step(dt,car.global_position,car.linear_velocity.length(),-car.global_basis.z.z,mode)
    if not clay.armed():
        _messages.erase(_clay_prompt)
    match event.get("event",""):
        "armed":
            _clay_prompt = "Глина · старт с места в %s · газ!" % MODE_NAMES[mode]
            _messages.append(_clay_prompt)
        "done":
            var metres := floorf(event["metres"]) # as shown
            var reached: String = "вершина!" if event["top"] else "%d м" % metres
            var stars := _clay_stars()
            var better := _submit("clay/%d" % event["mode"],metres)
            _messages.append("Глина · %s: %s%s%s" % [MODE_NAMES[event["mode"]],reached,"  ·  лучший результат" if better else "",_new_stars(stars,_clay_stars())])

func _clay_metres() -> Array:
    return range(MODE_NAMES.size()).map(func(mode: int) -> float: return book.record("clay/%d" % mode))

func _clay_stars() -> int:
    return ClayTrial.stars(_clay_metres())

func _clay_row() -> String:
    var words: Array[String] = ["Глина, м"]
    var metres := _clay_metres()
    for mode in metres.size():
        words.append(MODE_SHORT[mode]+" "+("%d" % metres[mode] if metres[mode]>0.0 else "—"))
    return "  ·  ".join(words)

## The kit works only on the pad, for the ordinary van on the ground.
func _step_drift(dt: float) -> void:
    var v := car.global_basis.orthonormalized().transposed()*car.linear_velocity
    var angle := absf(rad_to_deg(atan2(v.x,-v.z)))
    var points := floorf(slide.step(dt,v.length(),angle,drift.active and drift.blend>0.98)) # as shown
    if points==0.0:
        return
    var stars := _drift_stars()
    _submit("drift/best",points)
    _messages.append("Занос: %d  ·  рекорд %d%s" % [points,book.record("drift/best"),_new_stars(stars,_drift_stars())])

func _drift_stars() -> int:
    return DriftScore.stars(book.record("drift/best"))

func _drift_row() -> String:
    var best: float = book.record("drift/best")
    return "Дрифт  ·  лучший занос "+("%d" % best if best>0.0 else "—")

## Any vehicle with a trailer behind it.
func _step_bay(dt: float) -> void:
    var trailer: RigidBody3D = rig.attached
    if trailer==null:
        bay.step(dt,false,0,Vector2.ZERO,0.0,0.0,INF)
        _bay_problem = BayTrial.Problem.NONE
        return
    var kind := int(trailer.get_meta("kind"))
    var axle := _flat(trailer.global_position) # the origin of a trailer is the centre of its axle
    var drawbar := _flat(trailer.global_basis.z).normalized()
    var yaw_error := absf(rad_to_deg(drawbar.angle_to(Vector2(0.0,-1.0))))
    var speed := car.linear_velocity.length()
    var gap := INF if axle.y<BayTrial.REARM_Z else _cone_gap(kind,axle,drawbar) # not needed before the bays
    var event := bay.step(dt,true,kind,axle,yaw_error,speed,gap)
    _bay_problem = bay.problem(kind,axle,yaw_error,speed)
    _bay_yaw = yaw_error
    if event.is_empty():
        return
    _submit("bay/%d" % kind,event["stars"])
    _messages.append("%s в боксе  ·  звёзд: %d из 3%s" % [rig.title(trailer),event["stars"],"  ·  конус задет" if event["cone"] else ""])

## From the axis of the nearest cone of the bays to the vehicle or the trailer.
func _cone_gap(kind: int, axle: Vector2, drawbar: Vector2) -> float:
    var van := _flat(car.global_position)
    var nose := _flat(-car.global_basis.z).normalized()
    var gap := INF
    for bay_x in TrailerLayout.REVERSE_BAYS_X:
        for side: float in [-1.0,1.0]:
            var cone := Vector2(bay_x+side*TrailerLayout.REVERSE_CONE.x,TrailerLayout.REVERSE_CONE.y)
            gap = minf(gap,BayTrial.van_gap(cone,van,nose,car.eight_by_eight_variant>=0))
            gap = minf(gap,BayTrial.trailer_gap(cone,kind,axle,drawbar,rig.LENGTHS[kind]))
    return gap

func _flat(v: Vector3) -> Vector2:
    return Vector2(v.x,v.z)

func _bay_records() -> Array:
    return range(BayTrial.HALF_WIDTHS.size()).map(func(kind: int) -> float: return book.record("bay/%d" % kind))

func _bay_stars() -> int:
    return int(_bay_records().max())

func _bay_row() -> String:
    var records := _bay_records()
    var parked := records.filter(func(stars: float) -> bool: return stars>0.0).size()
    return "Задний ход с прицепом  ·  прицепов %d / %d" % [parked,records.size()]

## Any vehicle on the ground. Runs in every state, so that houses that do not count are not counted later.
func _step_streak(dt: float, counting: bool, airborne: bool) -> void:
    var houses := streak.step(dt,town.houses_broken(),counting)
    if airborne:
        houses = maxi(houses,streak.finish())
    if houses==0:
        return
    if airborne:
        _hold = maxf(_hold,MESSAGE_TIME) # the game has just said something about the take-off
    var stars := _streak_stars()
    _submit("cardboard/streak",houses)
    var words := "Картон: %d подряд  ·  рекорд %d%s" % [houses,book.record("cardboard/streak"),_new_stars(stars,_streak_stars())]
    if houses<town.HOUSES and town.houses_broken()>0:
        words += "  ·  отъедь, и городок соберётся заново"
    _messages.append(words)

func _streak_stars() -> int:
    return CardboardStreak.stars(int(book.record("cardboard/streak")))

func _streak_row() -> String:
    return "Картонный городок  ·  подряд %d / %d" % [book.record("cardboard/streak"),town.HOUSES]
