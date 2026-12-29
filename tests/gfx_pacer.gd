extends SceneTree
## The frame pacer of phones, checked with numbers: intervals fed by hand and a small simulated phone
## that turns the load of the graphics chip and the returned limit into the next interval.
var Pacer: GDScript
var failures := 0

## The queue of frames swings when the processor asks for frames as fast as the chip draws them or faster,
## and settles over about 15 frames otherwise, as measured on the M12. `queue_ms` is the room for frames
## that are not drawn yet: that long the processor keeps the pace of a limit that the chip cannot keep.
class Phone:
    const SWING := 8.0 # half of the 42/26 swing
    var load_ms := 34.0
    var queue_ms := 0.0
    var limit := 60
    var backlog := 0.0
    var amp := 0.0
    var sign := 1.0
    var clock := 0.0

    func step() -> float:
        var period := 1000.0/limit
        var gap := maxf(period,load_ms)
        if load_ms >= period*0.99:
            if backlog < queue_ms:
                gap = period
                amp = maxf(amp-SWING/15.0,0.0)
            else:
                amp = minf(amp+SWING/15.0,SWING)
        else:
            amp = maxf(amp-SWING/15.0,0.0)
        backlog = clampf(backlog+load_ms-gap,0.0,queue_ms)
        sign = -sign
        gap += amp*sign
        clock += gap/1000.0
        return gap

func _initialize() -> void:
    if ResourceLoader.exists("res://frame_pacer.gd"):
        Pacer = load("res://frame_pacer.gd")
    if Pacer==null:
        check(false,"the frame pacer exists")
    else:
        _fed()
        _loop(0.0)
        _loop(35.0)
    print("GFX PACER failures=",failures)
    quit(int(failures!=0))

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

## Feeds a repeating list of intervals for `seconds`; returns the limits.
func feed(pacer: RefCounted, gaps: Array, seconds: float) -> Array:
    var limits := []
    var clock := 0.0
    var i := 0
    while clock < seconds:
        var gap: float = gaps[i % gaps.size()]
        limits.append(pacer.limit_for(gap))
        clock += gap/1000.0
        i += 1
    return limits

## Runs the loop for `seconds`; returns the limits, the mean alternation and the share of swinging time.
func drive(pacer: RefCounted, phone: Phone, seconds: float) -> Dictionary:
    var start := phone.clock
    var limits := []
    var diffs := 0.0
    var swinging := 0.0
    var last := -1.0
    while phone.clock-start < seconds:
        var gap := phone.step()
        phone.limit = pacer.limit_for(gap)
        limits.append(phone.limit)
        if last >= 0.0:
            diffs += absf(gap-last)
            swinging += gap/1000.0 if absf(gap-last) > 8.0 else 0.0
        last = gap
    return {"limits":limits,"alt":diffs/maxi(limits.size()-1,1),"share":swinging/(phone.clock-start)}

## Seconds until the limit is 60 and stays there for two seconds; -1 if it does not in 20 s.
func back_to_top(pacer: RefCounted, phone: Phone) -> float:
    var start := phone.clock
    var since := -1.0
    while phone.clock-start < 20.0:
        phone.limit = pacer.limit_for(phone.step())
        if phone.limit != 60:
            since = -1.0
        elif since < 0.0:
            since = phone.clock
        elif phone.clock-since > 2.0:
            return since-start
    return -1.0

func _fed() -> void:
    for even: float in [16.7,34.0]:
        var limits := feed(Pacer.new(),[even],10.0)
        check(limits.min()==60 and limits.max()==60,"even %.1f ms keeps 60" % even)

    var pacer: RefCounted = Pacer.new()
    var limits := feed(pacer,[42.0,26.0],1.0)
    check(limits[-1] in [28,29],"42/26 gives 28 or 29 within a second (%d)" % limits[-1])

    # A full queue of frames empties slowly just below the chip: a few frames far below it come first.
    var drained := limits.filter(func(limit: int) -> bool: return limit<=23)
    check(drained.size()>0 and drained.size()<=8,"a swing is drained by a few frames far below the chip (%d)" % drained.size())

    for even: float in [16.7,34.0]:
        pacer = Pacer.new()
        limits = feed(pacer,[even],2.0)
        for hitch: float in [500.0,120.0]:
            limits.append(pacer.limit_for(hitch))
            limits.append_array(feed(pacer,[even],2.0))
        check(limits.min()==60,"one long frame changes nothing at %.1f ms (%d)" % [even,limits.min()])

    limits = feed(Pacer.new(),[42.0,26.0],20.0)
    check(limits.min()==20,"a swing that never ends steps down to 20 and no further (%d)" % limits.min())
    limits = feed(Pacer.new(),[95.0,60.0],20.0)
    check(limits.min()==20,"never below 20 (%d)" % limits.min())

    # A climb that starts the swing is given up at once: a swing that has grown takes long to die.
    pacer = Pacer.new()
    feed(pacer,[42.0,26.0],1.0)
    var held: int = pacer.limit
    for i in 200:
        if pacer.limit_for(1000.0/pacer.limit) > held:
            break
    var frames := 0
    while pacer.limit > held and frames < 40:
        pacer.limit_for(26.0 if frames%2==0 else 44.0)
        frames += 1
    feed(pacer,[1000.0/held],0.5)
    check(pacer.limit==held and frames<=6,"a step that swings is given up within 6 frames (%d, back to %d)" % [frames,pacer.limit])

    # A view heavier than the limit, with even frames, is no failed try: the wait does not grow,
    # so the climb after such a view is not late.
    pacer = Pacer.new()
    feed(pacer,[42.0,26.0],1.0)
    var climbs := 0
    var last: int = pacer.limit
    for limit: int in feed(pacer,[65.0],30.0):
        climbs += int(limit>last)
        last = limit
    check(climbs>=10,"a long heavy view with even frames does not put the next climb off (%d climbs in 30 s)" % climbs)

func _loop(queue_ms: float) -> void:
    var room := "queue %.0f ms: " % queue_ms
    # The loads of H, A, J and D on the M12 and the limit whose period is 2 % longer than each of them.
    for case: Array in [[33.4,29],[30.0,32],[37.7,26],[43.0,22]]:
        var phone := Phone.new()
        phone.load_ms = case[0]
        phone.queue_ms = queue_ms
        var pacer: RefCounted = Pacer.new()
        drive(pacer,phone,5.0)
        var result := drive(pacer,phone,10.0)
        var usual: Array = result.limits.duplicate()
        usual.sort()
        var held: int = usual[usual.size()/2]
        check(absi(held-case[1])<=2 and 1000.0/held>=case[0]*1.009,"%sload %.1f ms holds a limit near %d, below the chip (%d)" % [room,case[0],case[1],held])
        check(result.alt<=5.0 and result.share<0.1,"%sload %.1f ms stays even over 10 s (alternation %.1f ms, swinging %.0f %% of the time)" % [room,case[0],result.alt,result.share*100.0])

    # A load that falls a little: the climb passes over the right limit and must end on it, not below.
    for case: Array in [[43.0,33.4,29],[45.0,37.7,26]]:
        var falling := Phone.new()
        falling.load_ms = case[0]
        falling.queue_ms = queue_ms
        var climber: RefCounted = Pacer.new()
        drive(climber,falling,10.0)
        falling.load_ms = case[1]
        drive(climber,falling,15.0)
        var held: Array = drive(climber,falling,10.0).limits
        held.sort()
        check(absi(held[held.size()/2]-case[2])<=1,"%sload %.0f then %.1f ms ends near %d (%d)" % [room,case[0],case[1],case[2],held[held.size()/2]])

    var first := []
    var late := []
    for i in 10: # the first climb begins about 1.6 s after the start
        for failed: bool in [false,true]:
            var phone := Phone.new()
            phone.queue_ms = queue_ms
            var pacer: RefCounted = Pacer.new()
            # The load falls before a climb has failed, or after many failed ones.
            drive(pacer,phone,30.0+i*0.45 if failed else 0.8+i*0.1)
            phone.load_ms = 16.0
            (late if failed else first).append(back_to_top(pacer,phone))
    check(first.min()>=0.0 and first.max()<=3.0,"%sback to 60 within 3 s of a light load (%.1f s)" % [room,first.max()])
    check(late.min()>=0.0 and late.max()<=7.0,"%sand within 7 s after many failed tries (%.1f s)" % [room,late.max()])

    # A lighter load that 60 cannot keep: the limit comes up, and the frames stay even.
    var phone := Phone.new()
    phone.queue_ms = queue_ms
    var pacer: RefCounted = Pacer.new()
    drive(pacer,phone,10.0)
    phone.load_ms = 22.0
    drive(pacer,phone,10.0)
    var result := drive(pacer,phone,10.0)
    var usual: Array = result.limits.duplicate()
    usual.sort()
    check(usual[usual.size()/2]>=40 and result.alt<=5.0,"%sload 22 ms lifts the limit to 40 or more (%d) and stays even (%.1f ms)" % [room,usual[usual.size()/2],result.alt])
