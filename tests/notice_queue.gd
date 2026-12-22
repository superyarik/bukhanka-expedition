extends SceneTree
## The queue of messages shared by the trials and the hauls: order, spacing, withdrawal and holding.
const DT := 1.0/120.0
var Queue: GDScript
var failures := 0

func _initialize() -> void:
    if ResourceLoader.exists("res://notice_queue.gd"):
        Queue = load("res://notice_queue.gd")
    if Queue==null:
        check(false,"the message queue exists")
    else:
        _probe()
    print("NOTICE QUEUE failures=",failures)
    quit(int(failures!=0))

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

## Steps the queue and returns [[frame, message], …].
func run(queue: RefCounted, seconds: float) -> Array:
    var out := []
    for i in roundi(seconds/DT):
        var words: String = queue.step(DT)
        if not words.is_empty():
            out.append([i,words])
    return out

func words(out: Array) -> Array:
    return out.map(func(item: Array) -> String: return item[1])

func _probe() -> void:
    var queue: RefCounted = Queue.new()
    check(run(queue,3.0).is_empty(),"an empty queue says nothing")

    for text in ["первое","второе","третье"]:
        queue.push(text)
    var out := run(queue,8.0)
    check(words(out)==["первое","второе","третье"] and out[0][0]==0,"messages leave in order, the first one at once (%s)" % [out])
    check(absi(out[1][0]-300)<=1 and absi(out[2][0]-out[1][0]-300)<=1,"2.5 s apart (%s)" % [out])

    queue.push("одно")
    check(words(run(queue,0.1))==["одно"],"after a pause the next message leaves at once")
    queue.push("другое")
    out = run(queue,3.0)
    check(out.size()==1 and out[0][0]>280,"a message pushed later still waits for the last one (%s)" % [out])

    queue = Queue.new()
    for text in ["старт","итог"]:
        queue.push(text)
    queue.withdraw("старт")
    queue.withdraw("нет такого")
    check(words(run(queue,3.0))==["итог"],"a withdrawn message never leaves, the others stay")

    queue.push("ждёт")
    queue.clear()
    check(run(queue,3.0).is_empty(),"clear drops the waiting messages")
    queue.push("первое")
    queue.step(DT)
    queue.clear()
    queue.push("второе")
    out = run(queue,3.0)
    check(out.size()==1 and absi(out[0][0]-299)<=1,"but not the time of the message on the screen (%s)" % [out])

    queue = Queue.new()
    queue.hold(1.0)
    queue.push("итог")
    out = run(queue,2.0)
    check(out.size()==1 and absi(out[0][0]-119)<=1,"a hold delays the next message (%s)" % [out])
    queue = Queue.new()
    queue.hold(2.0)
    queue.hold(1.0)
    queue.push("итог")
    out = run(queue,3.0)
    check(out.size()==1 and absi(out[0][0]-239)<=1,"a shorter hold does not cut a longer one (%s)" % [out])
