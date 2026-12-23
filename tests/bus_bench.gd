extends "res://tests/bus_lap.gd"
## Regression bench of the passengers' comfort: 30 s of standing with sharks aboard, then a lap of route 1 in each of
## the two fast manners. The calm one is tests/bus_lap.gd. The calibration is in the header of bus_routes.gd.
const ORDINARY := {"top":45.0/3.6,"brake":3.2,"side":2.5,"pedal":0.0,"gas":1.0,"trough":INF} # up to 45 km/h, firm braking
const ROUGH := {"top":30.0,"brake":3.6,"side":3.5,"pedal":1.0,"gas":1.0,"trough":INF} # full throttle, the brake to the floor
## Two stars for the ordinary manner, one for the rough one. Measured over five drives each (2026-12-23): 23.0…28.3 with
## the speed ±1 m/s and the look ±2 m; 32.5…40.7 with the push to the side ±0.5 m/s² and the look ±2 m. The ordinary
## drive here took 22.0, a little less than any of the five.
const ORDINARY_LOSS := Vector2(18.0,30.0)
const ROUGH_LOSS := Vector2(30.1,50.0) # under 70 % is one star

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
    var loss := 100.0-await whole_lap(how)
    print("BENCH %s: loss %.1f %%, %.0f m in %.1f s" % [label,loss,driven,frames/120.0])
    check(loss>=guard.x and loss<=guard.y,"the %s manner takes %.1f…%.1f %% of a lap (%.1f)" % [label,guard.x,guard.y,loss])
