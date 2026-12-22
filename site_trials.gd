extends Node
## Optional trials at the sites. Each trial is a small object without a scene; this node feeds them with
## the state of the game, keeps their records in the logbook and words the messages. It only observes.
const ClayTrial = preload("res://clay_trial.gd")
const DriftScore = preload("res://drift_score.gd")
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
var _messages: Array[String] = [] # wait here: the game shows one message at a time, a new one replaces it
var _hold := 0.0 # s until the next message may leave
var _clay_prompt := "" # the last call to start; pointless once the van has left the start

func setup(book, car: Vehicle, drift: Node, rig: Node, town: Node) -> void:
    self.book = book
    self.car = car
    self.drift = drift
    self.rig = rig
    self.town = town

## Once per physics frame. Returns a message to show, or "". A take-off ends all attempts; outside free
## roam the waiting messages go too, because other texts belong there.
func step(dt: float, mode: int, eligible: bool, airborne: bool) -> String:
    if not eligible:
        cancel()
        _messages.clear()
    elif airborne:
        cancel()
    else:
        _step_clay(dt,mode)
        _step_drift(dt)
    _hold = maxf(_hold-dt,0.0)
    if _messages.is_empty() or _hold>0.0:
        return ""
    _hold = MESSAGE_TIME
    return _messages.pop_front()

## Ends all attempts without a result. Results that wait in the queue stay.
func cancel() -> void:
    _cancel_clay()
    slide.cancel()

## Text for the hint line while an attempt needs one, or "".
func hud() -> String:
    if slide.sliding:
        return "ЗАНОС  %d" % slide.current+("  ·  выровняй машину" if slide.full() else "")
    return ""

## Section of the logbook page: one row per trial.
func section() -> Dictionary:
    return {"title":"ИСПЫТАНИЯ","stars":total_stars(),"of":MAX_STARS,"rows":_rows()}

func total_stars() -> int:
    return _rows().reduce(func(sum: int, row: Array) -> int: return sum+row[1],0)

func _rows() -> Array:
    return [[_clay_row(),_clay_stars()],[_drift_row(),_drift_stars()]]

func _submit(key: String, value: float) -> bool:
    var better: bool = book.submit(key,value)
    improved = improved or better
    return better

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
            var reached: String = "вершина!" if event["top"] else "%d м" % event["metres"]
            var better := _submit("clay/%d" % event["mode"],event["metres"])
            _messages.append("Глина · %s: %s%s" % [MODE_NAMES[event["mode"]],reached,"  ·  лучший результат" if better else ""])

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
    var words := "Занос: %d  ·  рекорд %d" % [points,book.record("drift/best")]
    if _drift_stars()>stars:
        words += "  ·  звёзд: %d из 3" % _drift_stars()
    _messages.append(words)

func _drift_stars() -> int:
    return DriftScore.stars(book.record("drift/best"))

func _drift_row() -> String:
    var best: float = book.record("drift/best")
    return "Дрифт  ·  лучший занос "+("%d" % best if best>0.0 else "—")
