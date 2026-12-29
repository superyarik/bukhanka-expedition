extends RefCounted
## Even frame times on a phone. When the graphics chip is the slow one, the processor runs ahead and the
## queue of frames swings: a long frame, a short one, and so on. The physics then loses the part of a
## long frame above 33 ms. A frame limit a little below the rate of the chip damps the swing; a limit
## equal to it does not (see docs/graphics/baseline.md). So the limit follows the load.
## Takes the interval of every frame, returns Engine.max_fps. No nodes and no Engine: numbers in, numbers out.

const TOP := 60
const BOTTOM := 20
const WINDOW := 16      # frames judged at once, half a second at 30 FPS
const SWING := 7.0      # ms: a usual difference of neighbouring intervals above this is a swing
const MARGIN := 0.01    # the period of a new limit is this much longer than the mean frame
const LONG := 150.0     # ms: a load or a pause, not a part of the rhythm
const SETTLE := 16      # frames after a change of the limit: a swing needs about 15 to die
# A swing fills the queue of frames, and just below the chip it empties for seconds. A few frames
# far below the chip empty it at once.
const DRAIN := 0.8      # of the limit that comes after
const DRAIN_FRAMES := 4
# The way back up: a few frames at each higher limit, and only while the frames follow it.
const CLIMB := 1.12     # the next limit of a climb
const STEP_SKIP := 2    # frames that still have the pace of the limit before
const STEP_FRAMES := 8  # frames that judge a step
const FOLLOW := 1.03    # the mean of a step that follows its limit, to its period
const WAIT := 1000.0    # ms of even frames before a climb
const WAIT_MOST := 5000.0 # every failed climb doubles the wait up to this

var limit := TOP
var gaps := PackedFloat32Array()
var skip := 0
var since := 0.0       # ms since the limit changed
var wait := WAIT
var climbing := false
var climbed_from := TOP
var on_trial := false  # a climb has ended and the frames have not yet stayed even after it
var draining := 0      # frames left below the limit that comes after
var after := TOP

func limit_for(gap_ms: float) -> int:
    if gap_ms > LONG:
        gaps.clear()
        return limit
    since += gap_ms
    if draining > 0:
        draining -= 1
        if draining == 0:
            _set_limit(after,SETTLE)
        return limit
    if skip > 0:
        skip -= 1
        return limit
    gaps.append(gap_ms)
    if climbing:
        # Given up at the first swing: the longer it is fed, the longer it takes to die.
        if gaps.size() >= STEP_FRAMES or _broken():
            _judge_step()
        return limit
    if gaps.size() < WINDOW:
        return limit
    if gaps.size() > WINDOW:
        gaps.remove_at(0)
    if _swings():
        if on_trial: # the climb went too far: the queue of frames had hidden it
            _back_off()
        # The largest limit below the load; one lower when the frames still swing at it.
        _drain_to(mini(_target(_mean(),MARGIN),limit-1))
    elif since >= wait:
        if on_trial:
            on_trial = false
            if limit == TOP:
                wait = WAIT
        if limit < TOP:
            climbing = true
            climbed_from = limit
            _set_limit(_higher(),STEP_SKIP)
    return limit

func _judge_step() -> void:
    if not _broken() and not _swings() and _mean() <= 1000.0/limit*FOLLOW:
        if limit < TOP:
            _set_limit(_higher(),STEP_SKIP)
            return
        _set_limit(TOP,0)
    else:
        # What the chip has shown in this step, between where the climb began and the limit that failed:
        # the steps are wide, and the right limit is often between the last good one and this one.
        # The last two frames tell its pace: the first ones still had the pace of the limit.
        var chip := (gaps[-1]+gaps[-2])*0.5
        var swung := _broken() or _swings()
        var to := clampi(_target(chip,MARGIN),climbed_from,maxi(limit-1,climbed_from))
        if swung:
            _back_off()
            _drain_to(to)
        else: # late but even: a heavy view, not a failed try, and nothing to empty
            on_trial = false
            _set_limit(to,SETTLE)
            climbing = false
            return
    climbing = false
    on_trial = true

func _back_off() -> void:
    on_trial = false
    wait = minf(wait*2.0,WAIT_MOST)

func _set_limit(to: int, settle: int) -> void:
    limit = clampi(to,BOTTOM,TOP)
    skip = settle
    since = 0.0
    gaps.clear()

func _drain_to(to: int) -> void:
    after = clampi(to,BOTTOM,TOP)
    draining = DRAIN_FRAMES
    _set_limit(floori(after*DRAIN),0)

func _higher() -> int:
    return mini(ceili(limit*CLIMB),TOP)

## The largest limit whose period is longer than the frame by `margin`.
func _target(frame_ms: float, margin: float) -> int:
    return floori(1000.0/(frame_ms*(1.0+margin)))

## Two large differences in a row within a step: a long frame, a short one and a long one again.
func _broken() -> bool:
    var count := gaps.size()
    return count >= 3 and absf(gaps[count-1]-gaps[count-2]) > SWING and absf(gaps[count-2]-gaps[count-3]) > SWING

## The mean without the longest and the shortest frame, so that one hitch does not move it.
func _mean() -> float:
    var sorted := gaps.duplicate()
    sorted.sort()
    var sum := 0.0
    for i in range(1,sorted.size()-1):
        sum += sorted[i]
    return sum/(sorted.size()-2)

## The median difference of neighbours: a hitch makes two large ones, a swing makes most of them large.
func _swings() -> bool:
    var diffs := PackedFloat32Array()
    for i in range(1,gaps.size()):
        diffs.append(absf(gaps[i]-gaps[i-1]))
    diffs.sort()
    return diffs[diffs.size()/2] > SWING
