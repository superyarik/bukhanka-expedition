extends RefCounted
## Houses of the cardboard town smashed one after another. No scene: the coordinator feeds it numbers and
## owns texts and records.
## Longest pause between two houses, s. Checked 2026-12-22 in tests/site_trials.gd: a scripted driver takes all
## 12 houses at the first attempt, with pauses of 6.4 s at most, so the 10 s of the design stay.
const WINDOW := 10.0
const STARS: Array[int] = [4,8,12] # the last one is the whole town

var count := 0
var _broken := 0 # what the town reported last
var _pause := 0.0 # s since the last house of the streak

## `broken` is the number of houses that lie in pieces now; it falls when the town is rebuilt. Returns the
## length of a streak that has just ended, or 0; a single house is not a streak.
func step(dt: float, broken: int, counting: bool) -> int:
    var fresh := maxi(broken-_broken,0) if counting else 0
    _broken = broken
    _pause += dt
    var ended := 0
    if count>0 and _pause>WINDOW:
        ended = finish()
    if fresh>0:
        count = mini(count+fresh,STARS[-1])
        _pause = 0.0
    if count==STARS[-1]:
        ended = finish()
    return ended

## Ends the streak now. Returns its length, or 0 for less than two houses.
func finish() -> int:
    var houses := count
    cancel()
    return houses if houses>=2 else 0

## Ends the streak without a result.
func cancel() -> void:
    count = 0
    _pause = 0.0

static func stars(best: int) -> int:
    return STARS.filter(func(threshold: int) -> bool: return best>=threshold).size()
