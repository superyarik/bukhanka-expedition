extends "res://tests/bus_lap.gd"
## Whole laps of the routes 2, 3 and 4 as the player has them: the van of the route is taken in the garage and driven
## in 4H over the drawn roads by the driver of tests/bus_lap.gd. He is the calm one, up to 30 km/h, and he watches the
## road: he slows down for its ridges and pits. Each lap has to be worth three stars.
## Without slowing down the same laps lose far more, see the header of bus_routes.gd.
const WATCHFUL := {"top":30.0/3.6,"brake":1.5,"side":1.5,"pedal":0.0,"gas":0.5,"bump":1.2} # bump: m/s² up or down
const BUMP_REACH := 2.0 # m of the road on each side of a bump
const BUMP_LEAST := 2.5 # m/s
const TRACK := 0.74 # m from the axis of the van to a wheel
## The least comfort, 2.4 to 2.9 points under the least of five drives with the speed ±1 m/s and the look ±2 m, 2026-12-23.
## Driven: 99.8…99.9 on route 3, 99.9…100.0 on route 4, and 97.3…99.0 on route 2 with the common profile. With the `ease`
## of route 2 that is 98.9…99.6: computed, only the lap here was driven with it.
const LEAST := {2:96.5,3:97.0,4:97.0}
## On route 2 the ring leans to the side at (322, 339): up.y is 0.83 there.
const LEANS := {2:0.78,3:0.85,4:0.85}
var number := 2

func route_corners() -> PackedVector2Array:
    var links: Array = game.course.Layout.LINKS
    var spurs: Array = game.course.SPURS
    match number:
        2:
            # The hut of the timber depot stands on the ring at (144, 554): past it on the inside.
            return ring(-91.0,62.0,78)+PackedVector2Array([Vector2(154,544.5),Vector2(145,547),Vector2(136,552)])+ring(70.0,277.0,105)
        3:
            var up := PackedVector2Array()
            for z in range(285,351,5):
                up.append(Vector2(game.course.center_x(z),z))
            var lap := PackedVector2Array([Vector2(95,421),Vector2(169,497),Vector2(148,536),Vector2(137.5,549),Vector2(136,560),Vector2(144,569)])
            lap.append_array(PackedVector2Array(links[7].slice(1,4)))
            # Crates stand along the south edge of the road at (256…270, 616).
            lap.append_array(PackedVector2Array([Vector2(250,618.5),Vector2(262,621.5),Vector2(276,619.5)]))
            lap.append_array(PackedVector2Array(links[7].slice(5,10)))
            lap.append_array(PackedVector2Array([Vector2(425,310),Vector2(415,301.5)]))
            lap.append_array(PackedVector2Array(spurs[2].slice(1,6)))
            lap.append_array(PackedVector2Array([Vector2(62,263.3),Vector2(34,266.9),Vector2(25,268.5),Vector2(13,274)]))
            lap.append_array(up)
            # The branch begins behind the tower, on top of a bank: round both on the north side.
            lap.append_array(PackedVector2Array([Vector2(3,368),Vector2(2.3,392),Vector2(16,391),Vector2(27,384.5)]))
            var start := PackedVector2Array([Vector2(38,390),Vector2(66,404.7)])
            return start+lap+start+PackedVector2Array([Vector2(95,421)])
        _:
            var ford := PackedVector2Array(links[4].slice(1,7))
            return PackedVector2Array([Vector2(352,17.5)])+ford+PackedVector2Array([Vector2(366,168)])+ring(2.0,-15.5,10)+ford.slice(0,3)

## The driver sees the ridges and the pits of the road and slows down for them, as for a bend.
func ease_to(i: int) -> float:
    var a := line[maxi(i-2,0)]
    var c := line[mini(i+2,line.size()-1)]
    var wide_by := (c-a).normalized().orthogonal()*TRACK
    var bend := 0.0
    for side: float in [-1.0,1.0]:
        var heights: Array[float] = []
        for at: Vector2 in [a,line[i],c]:
            var wheel := at+wide_by*side
            heights.append(bus.ground.call(wheel.x,wheel.y))
        bend += (heights[0]+heights[2]-2.0*heights[1])/(BUMP_REACH*BUMP_REACH)*0.5
    return maxf(BUMP_LEAST,sqrt(manner.bump/maxf(absf(bend),0.0001)))

func _probe() -> void:
    if not start_game():
        return
    await seconds(0.5)
    for one: int in [2,3,4]:
        await _lap_of(one)
    print("BUS LAP ROUTES failures=",failures)
    quit(int(failures!=0))

func _lap_of(route: int) -> void:
    number = route
    loop.assign(Routes.route(route).stops)
    upright = LEANS[route]
    time = 700.0
    await take(Routes.VAN_ROUTE.find(route))
    await quiet()
    var carried: float = game.logbook.count("bus_sharks")
    var comfort := await whole_lap(WATCHFUL)
    await seconds(game.notices.MESSAGE_TIME*2.0)
    var ends := heard_of("Круг завершён: маршрут %d" % route)
    print("BUS LAP route %d: %.0f m in %.1f s, comfort %.1f %%, %d sharks, %.0f stars" % [route,driven,frames/120.0,comfort,game.logbook.count("bus_sharks")-carried,game.logbook.record("bus/%d/stars" % route)])
    check(ends.size()==1 and ends[0].contains("звёзд: 3 из 3") and heard_of("Пропущен").is_empty(),"route %d: three stars, no stop is skipped %s" % [route,ends])
    check(comfort>=LEAST[route] and game.logbook.record("bus/%d/comfort" % route)==floorf(comfort),"route %d: the lap keeps at least %.0f %% (%.1f)" % [route,LEAST[route],comfort])
    check(game.logbook.record("bus/%d/stars" % route)==3.0 and game.logbook.count("bus_sharks")>carried,"route %d: the lap is in the logbook" % route)
    check(game.mode==1,"route %d: all of it in 4H" % route)
