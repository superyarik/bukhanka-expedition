extends SceneTree
## Rules of the cardboard streak without the game: the pause between houses, the full town, breaks that do
## not count, a rebuilt town and the stars.
const CardboardTown = preload("res://cardboard_town.gd")
const DT := 1.0/120.0
var Streak: GDScript
var streak: RefCounted
var broken := 0 # what the town reports
var results: Array[int] = []
var failures := 0

func _initialize() -> void:
    if ResourceLoader.exists("res://cardboard_streak.gd"):
        Streak = load("res://cardboard_streak.gd")
    if Streak==null:
        check(false,"the cardboard streak exists")
        quit(1)
        return
    _pauses()
    _full_town()
    _not_counting()
    _rebuilt()
    _cancelled()
    _finished()
    _stars()
    print("CARDBOARD STREAK failures=",failures)
    quit(int(failures!=0))

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func fresh() -> void:
    streak = Streak.new()
    broken = 0
    results.clear()

func feed(seconds: float, counting := true) -> void:
    for i in roundi(seconds/DT):
        _step(counting)

func smash(houses := 1, counting := true) -> void:
    broken += houses
    _step(counting)

func _step(counting: bool) -> void:
    var done: int = streak.step(DT,broken,counting)
    if done!=0:
        results.append(done)

func _pauses() -> void:
    var window: float = Streak.WINDOW
    fresh()
    smash()
    feed(3.0)
    smash()
    feed(3.0)
    smash()
    check(streak.count==3,"three houses in a row (%d)" % streak.count)
    feed(window-0.1)
    check(results.is_empty() and streak.count==3,"no result 0.1 s before the window closes (%s)" % [results])
    feed(0.2)
    check(results==([3] as Array[int]) and streak.count==0,"the pause ends the streak of 3 (%s)" % [results])
    feed(window*2.0)
    check(results.size()==1,"one streak gives one result (%s)" % [results])

    fresh()
    smash()
    feed(window+1.0)
    check(results.is_empty() and streak.count==0,"a single house is not a streak (%s)" % [results])
    smash()
    check(results.is_empty() and streak.count==1,"the next house starts a new one (%d)" % streak.count)

func _full_town() -> void:
    fresh()
    for i in 12:
        check(results.is_empty(),"no result before house %d" % (i+1))
        smash()
        if i<11:
            feed(2.0)
    check(results==([12] as Array[int]) and streak.count==0,"the twelfth house ends the streak at once (%s)" % [results])
    fresh()
    smash(2)
    check(streak.count==2,"two houses in one frame both count")

func _not_counting() -> void:
    fresh()
    smash(1,false)
    feed(1.0,false)
    smash(1,false)
    check(streak.count==0 and results.is_empty(),"breaks that do not count start nothing (%d)" % streak.count)
    feed(1.0)
    check(streak.count==0,"and they are not counted later (%d)" % streak.count)
    smash()
    smash(1,false)
    smash()
    check(streak.count==2,"a break in between does not enter the streak (%d)" % streak.count)

func _rebuilt() -> void:
    fresh()
    for i in 5:
        smash()
    broken = 0
    feed(1.0)
    check(streak.count==5 and results.is_empty(),"a rebuilt town does not end the streak (%d)" % streak.count)
    smash()
    check(streak.count==6,"the next house goes on with it (%d)" % streak.count)

func _cancelled() -> void:
    fresh()
    smash(3)
    streak.cancel()
    feed(Streak.WINDOW+1.0)
    check(streak.count==0 and results.is_empty(),"a cancelled streak has no result (%s)" % [results])
    smash()
    check(streak.count==1,"after it only new houses count (%d)" % streak.count)

func _finished() -> void:
    fresh()
    smash(3)
    var houses: int = streak.finish()
    check(houses==3 and streak.count==0,"a streak finished early gives its length (%d)" % houses)
    feed(Streak.WINDOW+1.0)
    check(results.is_empty() and streak.finish()==0,"and only once (%s)" % [results])
    smash()
    houses = streak.finish()
    check(houses==0 and streak.count==0,"a single house finished early gives nothing (%d)" % houses)

func _stars() -> void:
    for sample: Array in [[0,0],[3,0],[4,1],[7,1],[8,2],[11,2],[12,3]]:
        check(Streak.stars(sample[0])==sample[1],"%d houses give %d" % sample)
    check(Streak.STARS[-1]==CardboardTown.HOUSES,"the last star is the whole town (%d of %d)" % [Streak.STARS[-1],CardboardTown.HOUSES])
