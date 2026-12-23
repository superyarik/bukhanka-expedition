extends SceneTree
## The rules of a bus lap without the game: queues, seats, the order of the stops, skips and the result.
var Run: GDScript
var failures := 0

func _initialize() -> void:
    if ResourceLoader.exists("res://bus_run.gd"):
        Run = load("res://bus_run.gd")
    if Run==null:
        check(false,"the rules of a lap exist")
        quit(1)
        return
    _queues()
    _laps()
    _start()
    _exchange()
    _behind()
    _skips()
    _skip_to_the_end()
    _back_at_the_start()
    _cancel()
    _result()
    _stars()
    print("BUS RUN failures=",failures)
    quit(int(failures!=0))

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func fresh(stops := 6, number := 1) -> RefCounted:
    var run: RefCounted = Run.new()
    run.prepare(stops,number)
    return run

func shark(to: int) -> Dictionary:
    return {"to":to,"size":0.65}

## A lap from stop 0 with queues written by hand: `queues[i]` lists where the sharks of stop i go.
func staged(queues: Array) -> RefCounted:
    var run := fresh(queues.size())
    for i in queues.size():
        run.queues[i].clear()
        for to: int in queues[i]:
            run.queues[i].append(shark(to))
    return run

func taken(run: RefCounted) -> int:
    return run.seats.size()-run.seats.count(null)

func _queues() -> void:
    check(fresh(6,7).queues==fresh(6,7).queues,"one seed gives the same queues")
    check(fresh(6,7).queues!=fresh(6,8).queues,"another seed gives other queues")
    var again := fresh(6,8)
    again.start(2)
    again.prepare(6,7)
    check(again.queues==fresh(6,7).queues,"also after another lap")
    var lengths := [0,0,0,0]
    var rides := [0,0,0,0]
    var ok := true
    for number in 500:
        var run := fresh(9,number)
        ok = ok and run.queues.size()==9
        for stop in run.queues.size():
            var queue: Array = run.queues[stop]
            if queue.size()<1 or queue.size()>3:
                ok = false
                continue
            lengths[queue.size()] += 1
            for one: Dictionary in queue:
                var ride := posmod(one.to-stop,9)
                if ride<1 or ride>3 or one.size<0.60 or one.size>0.70:
                    ok = false
                    continue
                rides[ride] += 1
    check(ok,"queues of 1…3 sharks of 0.60…0.70, for rides of 1…3 stops")
    check(absf(lengths[1]/4500.0-3.0/9.0)<0.03 and absf(lengths[2]/4500.0-4.0/9.0)<0.03 and absf(lengths[3]/4500.0-2.0/9.0)<0.03,"the queue lengths are 3 : 4 : 2 (%s)" % [lengths])
    var total: float = rides[1]+rides[2]+rides[3]
    check(absf(rides[1]/total-1.0/3.0)<0.03 and absf(rides[2]/total-1.0/3.0)<0.03 and absf(rides[3]/total-1.0/3.0)<0.03,"the rides are even (%s)" % [rides])

## Whole laps on every length of a route, from every stop, against a plain model of the rules.
func _laps() -> void:
    for stops: int in [3,6,9]:
        var bad := {}
        for number in 60:
            var at := number%stops
            var run := fresh(stops,number)
            var plan: Dictionary = run.start(at)
            var twin := fresh(stops,number)
            if twin.start(at)!=plan or twin.queues!=run.queues:
                bad["one seed, one lap"] = true
            for stop in stops:
                var from := posmod(stop-at,stops)
                for one: Dictionary in run.queues[stop]:
                    var to := posmod(one.to-at,stops)
                    to = stops if to==0 else to
                    if stop!=at and (to<=from or to>from+3):
                        bad["a ride of 1…3 stops within the lap"] = true
            var boarded: int = plan.in.size()
            for position in range(1,stops+1):
                var stop := (at+position)%stops
                var before: Array = run.seats.duplicate()
                var waiting: Array = run.queues[stop].duplicate()
                var out: Array[int] = []
                for i in 3:
                    if before[i]!=null and (before[i].to==stop or position==stops):
                        out.append(i)
                if run.next!=position or run.leaving(stop)!=out.size():
                    bad["next and leaving are right"] = true
                plan = run.arrive(stop)
                if plan.out!=out or plan.skipped!=0 or plan.final!=(position==stops):
                    bad["the plan names the seats that get out"] = true
                var room: int = 0 if position==stops else mini(waiting.size(),before.count(null)+out.size())
                if plan.in!=waiting.slice(0,room) or run.queues[stop]!=waiting.slice(room):
                    bad["the first in the queue get in"] = true
                if plan.left!=(0 if position==stops else waiting.size()-room):
                    bad["the rest are counted and stay"] = true
                if taken(run)>3 or run.seats.size()!=3:
                    bad["three seats at most"] = true
                boarded += plan.in.size()
            if run.active or taken(run)!=0 or run.carried!=boarded or run.skipped!=0:
                bad["everybody is out and carried at the end"] = true
        check(bad.is_empty(),"60 laps of %d stops %s" % [stops,bad.keys()])

func _start() -> void:
    var run := fresh()
    check(not run.active and run.arrive(1).is_empty() and run.leaving(1)==0,"no lap, no plan")
    check(run.start(-1).is_empty() and run.start(6).is_empty() and not run.active,"a lap needs a stop of the route")
    run = staged([[1,2],[2],[3],[4],[5],[0]])
    var plan: Dictionary = run.start(0)
    check(plan=={"skipped":0,"out":[],"in":[shark(1),shark(2)],"left":0,"final":false},"the start only takes sharks in")
    check(run.active and run.next==1 and run.carried==0 and run.skipped==0,"the lap runs, stop 1 is next")
    check(run.seats==[shark(1),shark(2),null],"the seats fill in order")
    check(run.start(2).is_empty() and run.next==1,"a running lap does not start again")
    check(Run.new().start(0).is_empty(),"no lap without prepared queues")

func _exchange() -> void:
    var run := staged([[2,1,3],[4,3,2],[5],[4],[5],[0]])
    run.start(0)
    check(run.leaving(1)==1,"one gets out at stop 1")
    check(run.arrive(1)=={"skipped":0,"out":[1],"in":[shark(4)],"left":2,"final":false},"out first, then in; two do not fit")
    check(run.seats==[shark(2),shark(4),shark(3)],"the newcomer has the free seat")
    check(run.queues[1]==[shark(3),shark(2)],"those who did not fit still wait")
    check(run.carried==1 and run.next==2,"one is carried")
    run = staged([[2,2,2],[2,3],[3],[4],[5],[0]])
    run.start(0)
    check(run.arrive(1)=={"skipped":0,"out":[],"in":[],"left":2,"final":false},"a full van: nobody out, nobody in")

func _behind() -> void:
    var run := staged([[3,3],[3],[4],[4],[5],[0]])
    run.start(0)
    run.arrive(1)
    run.arrive(2)
    var seats: Array = run.seats.duplicate()
    var queues: Array = run.queues.duplicate(true)
    check(run.arrive(1).is_empty() and run.arrive(2).is_empty() and run.leaving(1)==0,"a stop behind gives an empty plan")
    check(run.arrive(-1).is_empty() and run.arrive(6).is_empty(),"so does a stop that is not on the route")
    check(run.next==3 and run.skipped==0 and run.carried==0 and run.seats==seats and run.queues==queues,"and nothing changes")

func _skips() -> void:
    var run := staged([[1,2,4],[2],[3],[4,5],[5],[0]])
    run.start(0)
    check(run.leaving(3)==2,"two are late for their stops at stop 3")
    check(run.arrive(3)=={"skipped":2,"out":[0,1],"in":[shark(4),shark(5)],"left":0,"final":false},"stop 3 after stop 0: two skipped, the late ones get out here")
    check(run.skipped==2 and run.carried==2 and run.next==4,"the skips are counted")
    check(run.queues[1]==[shark(2)] and run.queues[2]==[shark(3)],"the sharks of the skipped stops still wait")
    check(run.arrive(1).is_empty(),"a skipped stop is behind")
    run.arrive(5)
    check(run.skipped==3 and run.next==6,"skips add up")

func _skip_to_the_end() -> void:
    var run := staged([[1,2],[2],[3],[4],[5],[0]])
    run.queues[0].append(shark(3))
    run.queues[0].append(shark(3))
    run.start(0)
    run.arrive(1)
    check(run.leaving(0)==3,"everybody gets out at the last position")
    var plan: Dictionary = run.arrive(0)
    check(plan=={"skipped":4,"out":[0,1,2],"in":[],"left":0,"final":true},"the last position empties the van and takes nobody")
    check(run.queues[0]==[shark(3)] and not run.active,"the queue there stays, the lap is over")
    check(run.arrive(1).is_empty() and run.leaving(1)==0,"nothing to serve after the lap")
    check(run.start(1).is_empty(),"a new lap needs fresh queues")
    run.prepare(6,2)
    check(not run.start(1).is_empty() and run.carried==0 and run.skipped==0 and run.next==1,"and starts from zero with them")

## The start ends the lap only after another stop.
func _back_at_the_start() -> void:
    var run := staged([[1,2],[2],[3],[4],[5],[0]])
    run.start(0)
    var seats: Array = run.seats.duplicate()
    for i in 3:
        check(run.leaving(0)==0 and run.arrive(0).is_empty(),"the start again before any other stop: an empty plan")
    check(run.active and run.next==1 and run.skipped==0 and run.carried==0 and run.seats==seats and run.result(100.0).is_empty(),"and nothing changes")
    check(run.arrive(3).skipped==2,"the lap goes on")
    var plan: Dictionary = run.arrive(0)
    check(plan.final and plan.skipped==2 and run.skipped==4 and not run.active,"after one other stop the start ends the lap, the skips count")

func _cancel() -> void:
    var run := fresh()
    run.start(2)
    run.arrive(3)
    run.cancel()
    check(not run.active and taken(run)==0 and run.arrive(4).is_empty(),"a cancelled lap is over and the van is empty")
    check(run.result(100.0).is_empty(),"it has no result")
    check(run.start(2).is_empty(),"after it a lap needs fresh queues")
    run.prepare(6,1)
    check(not run.start(2).is_empty(),"and starts with them")

## A finished lap of six stops that skipped the first `skip` stops after the start.
func finished(skip: int, riders := true) -> RefCounted:
    var run := staged([[4] if riders else [],[],[],[],[],[]])
    run.start(0)
    check(run.result(100.0).is_empty(),"no result on the way")
    for stop in range(1+skip,6):
        run.arrive(stop)
    run.arrive(0)
    return run

func _result() -> void:
    check(finished(0).result(93.7)=={"stars":3,"comfort":93,"carried":1,"skipped":0,"counted":true},"a clean lap, the comfort rounds down")
    check(finished(0).result(89.6)=={"stars":2,"comfort":89,"carried":1,"skipped":0,"counted":true},"89.6 % is not 90")
    check(finished(1).result(100.0)=={"stars":2,"comfort":90,"carried":1,"skipped":1,"counted":true},"a skip costs 10 % and the third star")
    check(finished(1).result(79.5)=={"stars":1,"comfort":69,"carried":1,"skipped":1,"counted":true},"the cost of a skip counts for the stars")
    check(finished(3).result(20.0)=={"stars":1,"comfort":0,"carried":1,"skipped":3,"counted":true},"the comfort stops at 0")
    # The shortest route: `fork`, `southbank` and back, past `northbank`.
    var run := staged([[1,1],[],[]])
    run.start(0)
    run.arrive(1)
    run.arrive(0)
    check(run.result(100.0)=={"stars":1,"comfort":90,"carried":2,"skipped":1,"counted":true},"on three stops a skip costs the second star too")
    check(finished(0,false).result(100.0)=={"stars":0,"comfort":100,"carried":0,"skipped":0,"counted":false},"a lap without passengers does not count")

func _stars() -> void:
    for sample: Array in [[100.0,0,5,6,3],[90.0,0,1,6,3],[89.6,0,5,6,2],[95.0,1,5,6,2],[70.0,1,5,6,2],[69.9,0,5,6,1],[95.0,2,5,6,1],[0.0,0,1,6,1],[100.0,0,0,6,0],
            [95.0,1,5,9,2],[95.0,1,5,5,2],[95.0,1,5,4,1],[95.0,1,5,3,1],[95.0,0,5,3,3],[70.0,0,5,3,2]]:
        var got: int = Run.stars(sample[0],sample[1],sample[2],sample[3])
        check(got==sample[4],"%.1f %%, skipped %d, carried %d, %d stops give %d stars (%d)" % (sample+[got]))
