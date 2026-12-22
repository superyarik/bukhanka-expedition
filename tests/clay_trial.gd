extends SceneTree
## Clay climb rules without the game: arming, the end of an attempt, metres, transfer mode and stars.
const ClayClimb = preload("res://clay_climb.gd")
const DT := 1.0/120.0
const PACE := 4.0 # m/s
var Trial: GDScript
var trial: RefCounted
var events: Array[Dictionary] = []
var at := Vector3.ZERO
var failures := 0

func _initialize() -> void:
    if ResourceLoader.exists("res://clay_trial.gd"):
        Trial = load("res://clay_trial.gd")
    if Trial==null:
        check(false,"the clay trial exists")
        quit(1)
        return
    _arming()
    _finishes()
    _modes()
    _crawl()
    _no_attempt()
    _stars()
    print("CLAY TRIAL failures=",failures)
    quit(int(failures!=0))

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func fresh(z: float) -> void:
    trial = Trial.new()
    events.clear()
    at = Vector3(ClayClimb.X,0.0,z)

func feed(speed: float, heading: float, mode: int) -> void:
    var event: Dictionary = trial.step(DT,at,speed,heading,mode)
    if not event.is_empty():
        events.append(event)

func stand(seconds: float, heading := 1.0, mode := 1) -> void:
    for i in roundi(seconds/DT):
        feed(0.0,heading,mode)

## Drives along the axis to `z`, forward or back; the nose always points up the slope.
func drive_to(z: float, mode := 1, pace := PACE) -> void:
    while not is_equal_approx(at.z,z):
        at.z = move_toward(at.z,z,pace*DT)
        feed(pace,1.0,mode)

## Stands at the start until armed, then forgets that event.
func arm(mode := 1) -> void:
    fresh(535.0)
    stand(0.5,1.0,mode)
    events.clear()

func only_event() -> Dictionary:
    return events[0] if events.size()==1 else {}

func _arming() -> void:
    fresh(535.0)
    stand(3.0)
    check(events==([{"event":"armed"}] as Array[Dictionary]),"standing at the start arms once (%s)" % [events])
    fresh(535.0)
    stand(3.0,-1.0)
    check(events.is_empty(),"facing downhill does not arm (%s)" % [events])
    for side: float in [-1.5,1.5]:
        fresh(535.0)
        at.x += side
        stand(3.0)
        check(events.is_empty(),"standing %.1f m off the axis does not arm (%s)" % [side,events])

func _finishes() -> void:
    arm()
    drive_to(571.0)
    var done := only_event()
    check(done.get("event")=="done" and done.get("top")==true and done.get("metres")==32.0,"the top gives 32 m (%s)" % [events])

    arm()
    drive_to(552.0)
    stand(1.9)
    check(events.is_empty(),"1.9 s of standing is not the end (%s)" % [events])
    stand(0.2)
    done = only_event()
    check(done.get("event")=="done" and done.get("top")==false and absf(done.get("metres",0.0)-14.0)<0.1,"2.1 s of standing at z=552 gives 14 m (%s)" % [events])

    arm()
    drive_to(552.0)
    stand(1.5)
    drive_to(553.0)
    stand(1.5)
    check(events.is_empty(),"moving on starts the standing time again (%s)" % [events])

    arm()
    drive_to(550.0)
    at.x = ClayClimb.X+1.5
    feed(PACE,1.0,1)
    done = only_event()
    check(done.get("event")=="done" and done.get("top")==false and absf(done.get("metres",0.0)-12.0)<0.1,"leaving the ruts at z=550 gives 12 m (%s)" % [events])

    arm()
    drive_to(548.0)
    drive_to(528.0)
    done = only_event()
    check(done.get("event")=="done" and absf(done.get("metres",0.0)-10.0)<0.1,"rolling back past the start ends with the highest point (%s)" % [events])

func _modes() -> void:
    arm(0)
    drive_to(545.0,0)
    drive_to(552.0,2)
    drive_to(571.0,1)
    check(only_event().get("mode")==2,"the attempt counts for the strongest mode (%s)" % [events])

## Slower than GO_SPEED all the way out of the start.
func _crawl() -> void:
    arm(2)
    drive_to(550.0,2,0.6)
    drive_to(556.0,0)
    stand(2.1,1.0,0)
    check(only_event().get("mode")==2,"a crawl in 4L counts for 4L after a change to 2H (%s)" % [events])
    arm()
    drive_to(545.0,1,0.6)
    stand(2.1)
    var done := only_event()
    check(done.get("event")=="done" and absf(done.get("metres",0.0)-7.0)<0.1,"a crawl to z=545 gives 7 m (%s)" % [events])

func _no_attempt() -> void:
    fresh(575.0)
    drive_to(525.0)
    check(events.is_empty(),"driving down from the top without a stop is not an attempt (%s)" % [events])
    arm()
    drive_to(550.0)
    trial.cancel()
    drive_to(560.0)
    stand(3.0)
    drive_to(571.0)
    check(events.is_empty(),"a cancelled attempt stays silent (%s)" % [events])
    at.z = 535.0
    stand(0.5)
    drive_to(571.0)
    check(events.size()==2 and events[1].get("top")==true,"the next stop at the start arms again (%s)" % [events])

    arm()
    drive_to(528.0)
    check(events.is_empty(),"backing out of the start is silent (%s)" % [events])
    arm()
    drive_to(538.9)
    stand(2.1)
    check(events.is_empty(),"a stop before 1 m is silent (%s)" % [events])
    arm()
    drive_to(539.1)
    stand(2.1)
    check(only_event().get("event")=="done","a stop after 1 m is a result (%s)" % [events])

func _stars() -> void:
    for sample: Array in [[[0,0,0,0],0],[[14,0,0,0],1],[[14,0,32,0],2],[[14,22,32,32],3],[[14,22,20,5],1]]:
        var got: int = Trial.stars(sample[0])
        check(got==sample[1],"%s metres give %d stars (%d)" % [sample[0],sample[1],got])
