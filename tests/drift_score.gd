extends SceneTree
## Drift score rules without the game: what earns points, the end of a slide, the limit and the stars.
const DT := 1.0/120.0
var Score: GDScript
var score: RefCounted
var results: Array[float] = []
var failures := 0

func _initialize() -> void:
    if ResourceLoader.exists("res://drift_score.gd"):
        Score = load("res://drift_score.gd")
    if Score==null:
        check(false,"the drift score exists")
        quit(1)
        return
    _slides()
    _no_points()
    _stars()
    print("DRIFT SCORE failures=",failures)
    quit(int(failures!=0))

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func fresh() -> void:
    score = Score.new()
    results.clear()

func feed(seconds: float, speed: float, angle: float, on_pad := true) -> void:
    for i in roundi(seconds/DT):
        var points: float = score.step(DT,speed,angle,on_pad)
        if points!=0.0:
            results.append(points)

func only_result() -> float:
    return results[0] if results.size()==1 else -1.0

func _slides() -> void:
    fresh()
    feed(3.0,10.0,30.0)
    check(score.sliding and results.is_empty(),"the slide goes on without a result (%s)" % [results])
    feed(0.7,10.0,0.0)
    check(only_result()>=295.0 and only_result()<=305.0 and not score.sliding,"3 s at 10 m/s and 30 degrees give 300 (%s)" % [results])

    fresh()
    feed(7.9,10.0,30.0)
    check(not score.full(),"the limit is not reached before 8 s")
    feed(12.1,10.0,30.0)
    var held: float = score.current
    check(score.full() and held>=795.0 and held<=805.0,"20 s give the points of 8 s (%.1f)" % held)
    feed(0.7,10.0,0.0)
    check(only_result()==held,"the end returns the same points (%s)" % [results])

    fresh()
    feed(1.0,10.0,30.0)
    feed(0.5,10.0,5.0)
    check(score.sliding and results.is_empty(),"0.5 s at 5 degrees do not end the slide (%s)" % [results])
    feed(1.0,10.0,30.0)
    feed(0.5,10.0,5.0)
    feed(1.0,10.0,30.0)
    feed(2.0,10.0,5.0)
    check(only_result()>=295.0 and only_result()<=305.0,"each gap is counted anew, one result (%s)" % [results])

    fresh()
    feed(3.0,10.0,30.0)
    score.cancel()
    check(not score.sliding and score.current==0.0,"a cancelled slide is forgotten")
    feed(2.0,10.0,0.0)
    check(results.is_empty(),"a cancelled slide has no result (%s)" % [results])

func _no_points() -> void:
    for sample: Array in [["10 degrees",10.0,10.0,true],["90 degrees",10.0,90.0,true],["4 m/s",4.0,40.0,true],["off the pad",10.0,30.0,false]]:
        fresh()
        feed(3.0,sample[1],sample[2],sample[3])
        check(score.current==0.0 and not score.sliding and results.is_empty(),"%s: no slide" % sample[0])
        feed(1.0,10.0,30.0)
        var before: float = score.current
        feed(0.5,sample[1],sample[2],sample[3])
        check(before>0.0 and score.current==before,"%s inside a slide: the points do not grow" % sample[0])
    fresh()
    feed(0.3,10.0,30.0)
    feed(2.0,10.0,0.0)
    check(results.is_empty() and not score.sliding,"a slide of 0.3 s is too weak for a result (%s)" % [results])

func _stars() -> void:
    var steps: Array = Score.STARS
    check(steps.size()==3 and steps[0]<steps[1] and steps[1]<steps[2],"three growing thresholds (%s)" % [steps])
    check(Score.stars(0.0)==0 and Score.stars(steps[0]-1.0)==0,"no star below the first threshold")
    for i in 3:
        check(Score.stars(steps[i])==i+1,"%d points give %d" % [steps[i],i+1])
