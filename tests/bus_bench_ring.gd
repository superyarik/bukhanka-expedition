extends "res://tests/bus_lap_routes.gd"
## Whole laps of route 2 by drivers who do not watch the road, judged with the `ease` of that route: the ring road is
## broken, but driving over it without a care still costs stars.
## Losses, five drives each with the speed ±1 m/s and the look ±2 m, 2026-12-23: 28.2…38.3 at 30 km/h, and
## 12.1…16.6 with 15 km/h on the saw-toothed part. The drives here lose 28.9 and 13.0; it was 33.8 and 17.3 while their
## line went round a hut that stood on the road at (144, 554). One star is over 30, three are up to 10:
## the first driver is on the line between one star and two, so his stars are printed and not checked.
const STEADY_LOSS := Vector2(20.0,45.0)
const SAW_LOSS := Vector2(10.0,21.0)
var saw := INF # m/s on the saw-toothed part

func ease_to(i: int) -> float:
    return saw if line[i].x<0.0 and line[i].y>305.0 and line[i].y<512.0 else INF

func _probe() -> void:
    if not start_game():
        return
    await seconds(0.5)
    await take(1)
    number = 2
    loop.assign(Routes.route(2).stops)
    time = 700.0
    # They lean and wander more than the one who watches the road.
    upright = 0.70
    stray = 5.5
    await bench("30 km/h whatever the road",INF,STEADY_LOSS)
    await bench("the same, but 15 km/h on the saw-toothed part",15.0/3.6,SAW_LOSS,2.0)
    print("BUS BENCH RING failures=",failures)
    quit(int(failures!=0))

## `stars` = 0: not checked.
func bench(label: String, on_saw: float, guard: Vector2, stars := 0.0) -> void:
    saw = on_saw
    game.logbook._cfg.set_value("records","bus/2/stars",0.0)
    var loss := 100.0-await whole_lap(CALM)
    var got: float = game.logbook.record("bus/2/stars")
    print("BENCH %s: loss %.1f %%, %.0f stars, %.0f m in %.1f s" % [label,loss,got,driven,frames/120.0])
    check(loss>=guard.x and loss<=guard.y,"%s: %.1f…%.1f %% (%.1f)" % [label,guard.x,guard.y,loss])
    if stars>0.0:
        check(got==stars,"%s: %.0f stars (%.0f)" % [label,stars,got])
