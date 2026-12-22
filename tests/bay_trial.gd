extends SceneTree
## Rules of the trailer bay without the game: standing time, accuracy, the cone and one event per approach.
const Rig = preload("res://trailer_rig.gd")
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
    _from_behind()
    _through_the_yard()
    _problems()
    _other_trailer()
    _gaps()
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
    fresh()
    stand(2.0,Vector2(BAY,400.0),13.0)
    stand(0.9,Vector2(BAY,400.0),11.0)
    check(events.is_empty(),"the time does not run while the trailer is too crooked (%s)" % [events])
    fresh()
    stand(0.6)
    stand(0.5)
    trial.cancel()
    stand(3.0)
    check(events.size()==1,"cancel does not make a new approach (%d)" % events.size())

## The spec asks for reverse: a trailer pulled in through the closed end does not count.
func _from_behind() -> void:
    fresh()
    stand(0.1,Vector2(BAY,387.0))
    stand(0.1,Vector2(BAY,415.0))
    stand(3.0)
    check(events.is_empty(),"forward through the closed end gives nothing (%s)" % [events])
    trial.cancel()
    stand(3.0)
    check(events.is_empty(),"cancel does not make it a reverse (%s)" % [events])
    stand(0.1,Vector2(BAY,387.0))
    stand(1.1)
    check(only_stars()==3,"a way out past z=388 makes a new approach (%s)" % [events])

## North of the closed end is a normal place to be: only the way in over the back line of a bay spoils it.
func _through_the_yard() -> void:
    const LANE := 242.0
    fresh()
    for z: float in [387.0,389.5,400.0,412.0,409.0,408.0,395.0,389.5]:
        stand(0.1,Vector2(LANE,z),2.0,1.0)
    stand(0.1,Vector2(BAY,389.5),1.0,1.0)
    stand(0.1,Vector2(BAY,395.0),1.0,1.0)
    stand(5.0,Vector2(BAY,400.0),1.0)
    check(only_stars()==3,"north up the through lane to z=412, then a clean reverse (%s)" % [events])
    fresh()
    stand(0.1,Vector2(BAY,412.0),2.0,1.0)
    stand(0.1,Vector2(BAY+7.0,412.0),2.0,1.0)
    stand(0.1,Vector2(BAY+7.0,400.0),2.0,1.0)
    stand(0.1,Vector2(BAY,390.0),2.0,1.0)
    stand(1.1)
    check(only_stars()==3,"past the back line between two bays is not a way in (%s)" % [events])
    fresh()
    for z: float in [387.0,400.0,408.0,409.0,408.0]:
        stand(0.1,Vector2(BAY+1.0,z),2.0,1.0)
    stand(3.0)
    stand(0.1,Vector2(BAY,389.0),2.0,1.0)
    stand(3.0)
    check(events.is_empty(),"in too deep and forward again gives nothing (%s)" % [events])
    stand(0.1,Vector2(BAY,387.0),2.0,1.0)
    stand(1.1)
    check(only_stars()==3,"until the trailer leaves past z=388 (%s)" % [events])

## What the bay hint is about; the first match wins.
func _problems() -> void:
    var P: Dictionary = Trial.Problem
    for sample: Array in [
            ["a valid position",Vector2(BAY,400.0),2.0,0.0,2,P.NONE],
            ["12.0 degrees",Vector2(BAY,400.0),12.0,0.0,2,P.NONE],
            ["12.4 degrees",Vector2(BAY,400.0),12.4,0.0,2,P.CROOKED],
            ["crooked, beside the axis and shallow",Vector2(BAY+2.5,394.0),20.0,0.0,2,P.CROOKED],
            ["beside the axis and shallow",Vector2(BAY-2.1,394.0),2.0,0.0,2,P.SIDE],
            ["the boat 2.0 m off the axis",Vector2(BAY+2.0,400.0),2.0,0.0,2,P.NONE],
            ["the car carrier 2.0 m off the axis",Vector2(BAY+2.0,400.0),2.0,0.0,3,P.SIDE],
            ["z=395.9",Vector2(BAY,395.9),2.0,0.0,2,P.SHALLOW],
            ["z=405.6",Vector2(BAY,405.6),2.0,0.0,2,P.DEEP],
            ["moving",Vector2(BAY,400.0),20.0,0.3,2,P.NONE],
            ["in front of the bay",Vector2(BAY,392.9),20.0,0.0,2,P.NONE],
            ["behind the bay",Vector2(BAY,408.6),20.0,0.0,2,P.NONE],
            ["beside the bay",Vector2(BAY+3.2,400.0),20.0,0.0,2,P.NONE]]:
        fresh()
        stand(0.1,sample[1],sample[2],sample[3],1.0,true,sample[4])
        var got: int = trial.problem(sample[4],sample[1],sample[2],sample[3])
        check(got==sample[5],"bay hint, %s: case %d (%d)" % [sample[0],sample[5],got])
    var at := Vector2(BAY,400.0)
    fresh()
    stand(0.1,Vector2(BAY,409.0),20.0,1.0)
    stand(0.1,at,20.0)
    check(trial.problem(2,at,20.0,0.0)==P.SPENT,"over the back line: spent comes before crooked")
    fresh()
    stand(3.0)
    check(events.size()==1 and trial.problem(2,at,2.0,0.0)==P.NONE,"no hint while it stands where it got its result")
    stand(0.1,at,2.0,1.0)
    stand(0.1)
    check(trial.problem(2,at,2.0,0.0)==P.SPENT,"parked again without a way out: spent")
    stand(0.1,Vector2(BAY,387.0),2.0,1.0)
    stand(0.1)
    check(trial.problem(2,at,2.0,0.0)==P.NONE,"a new approach has no hint")

func _other_trailer() -> void:
    fresh()
    stand(0.1,Vector2(BAY,392.0),2.0,1.0,0.1)
    stand(1.1)
    events.clear()
    stand(1.1,Vector2(BAY,400.0),2.0,0.0,1.0,true,1)
    check(only_stars()==3 and not events[0]["cone"],"another trailer has its own approach (%s)" % [events])

## Distance from a cone to the van and to the trailer; the axle or the van stands at zero, nose to -Z.
func _gaps() -> void:
    const NOSE := Vector2(0.0,-1.0)
    var touch: float = Trial.CONE_RADIUS
    check(is_equal_approx(Trial.box_gap(Vector2(3.0,-6.0),Vector2.ZERO,NOSE,1.0,2.0,0.0),5.0),"the distance to a corner")
    var turned: float = Trial.box_gap(Vector2(3.0,0.0),Vector2.ZERO,Vector2.RIGHT,1.0,2.0,0.5)
    check(is_equal_approx(turned,1.0),"the rectangle turns with the nose (%.2f)" % turned)
    for kind in 4:
        var length: float = Rig.LENGTHS[kind]
        var tail: float = Trial.TAILS[kind]
        for sample: Array in [
                ["0.3 m behind the tail",Vector2(0.0,tail+0.3),false],
                ["0.2 m behind the tail",Vector2(0.0,tail+0.2),true],
                ["0.4 m beside the drawbar",Vector2(0.4,-(Trial.FRONTS[kind]+length)*0.5),false],
                ["on the drawbar",Vector2(0.0,-length+0.1),true],
                ["0.3 m beside the body",Vector2(Trial.HALF_WIDTHS[kind]+0.3,0.0),false],
                ["0.2 m beside the body",Vector2(Trial.HALF_WIDTHS[kind]+0.2,0.0),true]]:
            var gap: float = Trial.trailer_gap(sample[1],kind,Vector2.ZERO,NOSE,length)
            check((gap<touch)==sample[2],"trailer %d, a cone %s: %.2f m" % [kind,sample[0],gap])
    var corner: float = Trial.trailer_gap(Vector2(1.15,2.65),3,Vector2.ZERO,NOSE,Rig.LENGTHS[3])
    check(corner==0.0,"the rear corner of the car carrier over a cone (%.2f)" % corner)
    for eight: bool in [false,true]:
        var size: Vector2 = Trial.EIGHT_HALF if eight else Trial.VAN_HALF
        for sample: Array in [
                ["0.3 m ahead",Vector2(0.0,-size.y-0.3),false],
                ["0.2 m ahead",Vector2(0.0,-size.y-0.2),true],
                ["0.3 m beside",Vector2(size.x+0.3,0.0),false],
                ["0.2 m beside",Vector2(size.x+0.2,0.0),true]]:
            var gap: float = Trial.van_gap(sample[1],Vector2.ZERO,NOSE,eight)
            check((gap<touch)==sample[2],"8x8 %s, a cone %s: %.2f m" % [eight,sample[0],gap])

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
