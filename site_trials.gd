extends Node
## Optional trials at the sites. Each trial is a small object without a scene; this node feeds them with
## the state of the game, keeps their records in the logbook and words the messages. It only observes.
const ClayTrial = preload("res://clay_trial.gd")
const MODE_NAMES: Array[String] = ["2H","4H","4L","4L+БЛОК"]
const MODE_SHORT: Array[String] = ["2H","4H","4L","БЛОК"] # for the narrow row of the logbook
const MAX_STARS := 12

var improved := false # a new record; the game reads and clears it
var book
var car: Vehicle
var drift: Node
var rig: Node
var town: Node
var clay := ClayTrial.new()
var _messages: Array[String] = [] # one per frame leaves, so two results at once are both shown

func setup(book, car: Vehicle, drift: Node, rig: Node, town: Node) -> void:
    self.book = book
    self.car = car
    self.drift = drift
    self.rig = rig
    self.town = town

## Once per physics frame. Returns a message to show, or "".
func step(dt: float, mode: int, eligible: bool, airborne: bool) -> String:
    if eligible:
        _step_clay(dt,mode,airborne)
    else:
        cancel()
    return "" if _messages.is_empty() else _messages.pop_front()

## Ends all attempts without a result.
func cancel() -> void:
    clay.cancel()

## Text for the hint line while an attempt needs one, or "".
func hud() -> String:
    return ""

## Section of the logbook page: one row per trial.
func section() -> Dictionary:
    return {"title":"ИСПЫТАНИЯ","stars":total_stars(),"of":MAX_STARS,"rows":[[_clay_row(),_clay_stars()]]}

func total_stars() -> int:
    return _clay_stars()

func _submit(key: String, value: float) -> bool:
    var better: bool = book.submit(key,value)
    improved = improved or better
    return better

## Only the ordinary van: the 8x8 has no transfer case.
func _step_clay(dt: float, mode: int, airborne: bool) -> void:
    if airborne or car.eight_by_eight_variant>=0:
        clay.cancel()
        return
    var event := clay.step(dt,car.global_position,car.linear_velocity.length(),-car.global_basis.z.z,mode)
    match event.get("event",""):
        "armed":
            _messages.append("Глина · старт с места в %s · газ!" % MODE_NAMES[mode])
        "done":
            var reached: String = "вершина!" if event["top"] else "%d м" % event["metres"]
            var better := _submit("clay/%d" % event["mode"],event["metres"])
            _messages.append("Глина · %s: %s%s" % [MODE_NAMES[event["mode"]],reached,"  ·  лучший результат" if better else ""])

func _clay_metres() -> Array:
    return range(MODE_NAMES.size()).map(func(mode: int) -> float: return book.record("clay/%d" % mode))

func _clay_stars() -> int:
    return ClayTrial.stars(_clay_metres())

func _clay_row() -> String:
    var words: Array[String] = ["Глина"]
    var metres := _clay_metres()
    for mode in metres.size():
        var reached := "—"
        if metres[mode]>=ClayTrial.LENGTH:
            reached = "вершина"
        elif metres[mode]>0.0:
            reached = "%d м" % metres[mode]
        words.append(MODE_SHORT[mode]+" "+reached)
    return "  ·  ".join(words)
