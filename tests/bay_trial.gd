extends SceneTree
## Rules of the trailer bay without the game: standing time, accuracy, the cone and one event per approach.
const DT := 1.0/120.0
const BAY := 214.0
var Trial: GDScript
var trial: RefCounted
var events: Array[Dictionary] = []
var failures := 0

func _initialize() -> void:
    if ResourceLoader.exists("res://bay_trial.gd"):
        Trial = load("res://bay_trial.gd")
    if Trial==null:
        check(false,"the bay trial exists")
        quit(1)
        return
    _standing()
    _accuracy()
    _outside()
    _cone()
    _grades()
    print("BAY TRIAL failures=",failures)
    quit(int(failures!=0))

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func fresh() -> void:
    trial = Trial.new()
    events.clear()

func stand(seconds: float, axle := Vector2(BAY,400.0), yaw := 2.0, speed := 0.0, gap := 1.0, towing := true, kind := 2) -> void:
    for i in roundi(seconds/DT):
        var event: Dictionary = trial.step(DT,towing,kind,axle,yaw,speed,gap)
        if not event.is_empty():
            events.append(event)

## Stars of the only event, or -1.
func only_stars() -> int:
    return events[0]["stars"] if events.size()==1 else -1

func _standing() -> void:
    fresh()
    stand(0.9)
    check(events.is_empty(),"0.9 s is too short (%s)" % [events])
    stand(0.2)
    check(events==([{"event":"parked","kind":2,"stars":3,"cone":false}] as Array[Dictionary]),"1.1 s gives three stars (%s)" % [events])
    stand(60.0)
    check(events.size()==1,"another minute gives nothing more (%d)" % events.size())
    stand(0.1,Vector2(BAY,390.0))
    stand(1.1)
    check(events.size()==1,"z=390 is not a new approach (%d)" % events.size())
    stand(0.1,Vector2(BAY,387.0))
    stand(1.1)
    check(events.size()==2,"a new approach after z=387 counts (%d)" % events.size())
    fresh()
    stand(0.6)
    stand(0.1,Vector2(BAY,400.0),2.0,0.5)
    stand(0.6)
    check(events.is_empty(),"moving starts the time again (%s)" % [events])
    fresh()
    stand(0.6)
    trial.cancel()
    stand(0.6)
    check(events.is_empty(),"cancel starts the time again (%s)" % [events])
    stand(0.5)
    trial.cancel()
    stand(3.0)
    check(events.size()==1,"cancel does not make a new approach (%d)" % events.size())

func _accuracy() -> void:
    fresh()
    stand(1.1,Vector2(BAY,400.0),10.0)
    check(only_stars()==1,"10 degrees give one star (%s)" % [events])
    fresh()
    stand(1.1,Vector2(BAY+0.5,400.0),5.0)
    check(only_stars()==2,"5 degrees and 0.5 m give two stars (%s)" % [events])
    fresh()
    stand(0.1,Vector2(BAY,392.0),2.0,1.0,0.1)
    stand(1.1,Vector2(BAY-0.2,400.0))
    check(only_stars()==2 and events[0]["cone"],"2 degrees, 0.2 m and a cone give two stars (%s)" % [events])

func _outside() -> void:
    for sample: Array in [
            ["nose first",Vector2(BAY,400.0),175.0,0.0,true,2],
            ["13 degrees",Vector2(BAY,400.0),13.0,0.0,true,2],
            ["2.3 m off the axis",Vector2(BAY+2.3,400.0),2.0,0.0,true,2],
            ["the car carrier 2.0 m off the axis",Vector2(BAY+2.0,400.0),2.0,0.0,true,3],
            ["not deep enough",Vector2(BAY,394.0),2.0,0.0,true,2],
            ["too deep",Vector2(BAY,406.0),2.0,0.0,true,2],
            ["without a trailer",Vector2(BAY,400.0),2.0,0.0,false,2],
            ["0.5 m/s",Vector2(BAY,400.0),2.0,0.5,true,2]]:
        fresh()
        stand(3.0,sample[1],sample[2],sample[3],1.0,sample[4],sample[5])
        check(events.is_empty(),"no result: %s (%s)" % [sample[0],events])
    for sample: Array in [[2.0,2],[1.8,3]]:
        fresh()
        stand(1.1,Vector2(BAY+sample[0],400.0),2.0,0.0,1.0,true,sample[1])
        check(only_stars()==1,"trailer %d still fits %.1f m off the axis (%s)" % [sample[1],sample[0],events])
    for x: float in [200.0,228.0]:
        fresh()
        stand(1.1,Vector2(x,400.0))
        check(only_stars()==3,"the bay at x=%d counts too (%s)" % [x,events])

func _cone() -> void:
    fresh()
    stand(0.1,Vector2(BAY,392.0),2.0,1.0,0.1)
    stand(1.1)
    check(events.size()==1 and events[0]["cone"] and events[0]["stars"]==2,"a cone touched on the way in is remembered (%s)" % [events])
    events.clear()
    stand(0.1,Vector2(BAY,387.0))
    stand(1.1)
    check(only_stars()==3 and not events[0]["cone"],"a new approach forgets the cone (%s)" % [events])
    fresh()
    stand(0.1,Vector2(BAY,392.0),2.0,1.0,0.26)
    stand(1.1)
    check(only_stars()==3,"0.26 m from the axis of a cone is not a touch (%s)" % [events])

func _grades() -> void:
    for sample: Array in [[0.0,0.0,false,3],[3.0,0.3,false,3],[3.0,0.3,true,2],[3.1,0.0,false,2],[0.0,0.31,false,2],
            [6.0,0.6,true,2],[6.1,0.0,false,1],[0.0,0.61,false,1],[12.0,2.0,true,1],[12.1,0.0,false,0]]:
        var got: int = Trial.grade(sample[0],sample[1],sample[2])
        check(got==sample[3],"%.1f degrees, %.2f m, cone %s: %d stars (%d)" % [sample[0],sample[1],sample[2],sample[3],got])
