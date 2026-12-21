extends SceneTree
var faults := 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    if ok:
        print("PASS ",label)
    else:
        faults += 1
        printerr("FAIL ",label)

func _run() -> void:
    var script = load("res://route_run.gd")
    if script == null:
        check(false,"route run logic exists")
        quit(1)
        return
    var g = script.new()
    g.configure(PackedVector3Array([Vector3(0,0,10),Vector3(1,0,20),Vector3(2,0,30)]))
    g.advance(3.0,Vector3(0,0,0),Vector3(0,0,12))
    check(g.done == 0 and is_zero_approx(g.elapsed),"ready state does not advance")
    g.start_at(Vector3.ZERO)
    g.advance(1.0,Vector3(1,0,11),Vector3(1,0,21))
    check(g.done == 0,"skipped first gate does not count")
    g.advance(1.0,Vector3(11,0,9),Vector3(11,0,11))
    check(g.done == 0,"wide crossing does not count")
    g.advance(1.0,Vector3(0,0,11),Vector3(0,0,9))
    check(g.done == 0,"wrong direction does not count")
    g.advance(1.0,Vector3(0,0,9),Vector3(0,0,11))
    check(g.done == 1 and g.elapsed >= 4,"first ordered gate records a split")
    g.recover()
    check(g.done == 1 and g.rescues == 1 and is_equal_approx(g.total(),g.elapsed + 5.0),"recovery preserves gate and adds five seconds")
    g.advance(1.0,Vector3(1,0,18),Vector3(2,0,32))
    check(g.done == 3 and g.is_finished(),"both valid crossings count in a long step; finish reached")
    var stamp: float = g.total()
    g.advance(11.0,Vector3(2,0,32),Vector3(2,0,55))
    check(is_equal_approx(stamp,g.total()),"clock stops at finish")
    g.reset()
    check(g.done == 0 and g.rescues == 0 and is_zero_approx(g.elapsed),"restart clears progress")
    quit(1 if faults else 0)
