extends "res://tests/bus_lap.gd"
## Regression bench of the passengers' comfort: 30 s of standing with sharks aboard, then a lap of route 1 in each of
## the two fast manners. The calm one is tests/bus_lap.gd. The calibration is in the header of bus_routes.gd.
const ORDINARY := {"top":45.0/3.6,"crest":INF,"brake":3.2,"side":2.5,"pedal":0.0} # up to 45 km/h, firm braking
const ROUGH := {"top":30.0,"crest":INF,"brake":3.6,"side":3.5,"pedal":1.0} # full throttle, the brake to the floor
## 0.8 of the least and 1.25 of the greatest loss over five drives (2026-12-23): 20.9…27.8 with the speed ±1 m/s and the
## look ±2 m; 25.9…29.8 with the push to the side ±0.5 m/s² and the look ±2 m.
const ORDINARY_LOSS := Vector2(17.0,35.0)
const ROUGH_LOSS := Vector2(20.5,37.5)

func _probe() -> void:
    if not start_game():
        return
    await seconds(0.5)
    await set_off(ORDINARY)
    await serve_stop(0)
    Input.action_press("Brakes")
    await seconds(30.0)
    release()
    check(riders()>0 and bus.active() and bus.care.integrity==100.0,"30 s of standing with %d aboard take nothing (%.2f)" % [riders(),100.0-bus.care.integrity])
    bus.leave()
    await bench("ordinary",ORDINARY,ORDINARY_LOSS)
    await bench("rough",ROUGH,ROUGH_LOSS)
    print("BUS BENCH failures=",failures)
    quit(int(failures!=0))

func bench(label: String, how: Dictionary, guard: Vector2) -> void:
    next = 0
    driven = 0.0
    frames = 0
    var loss := 100.0-await whole_lap(how)
    print("BENCH %s: loss %.1f %%, %.0f m in %.1f s" % [label,loss,driven,frames/120.0])
    check(loss>=guard.x and loss<=guard.y,"the %s manner takes %.1f…%.1f %% of a lap (%.1f)" % [label,guard.x,guard.y,loss])
