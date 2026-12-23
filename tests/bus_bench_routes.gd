extends "res://tests/bus_lap_routes.gd"
## The rough places of the routes 2…4, risks 7…9 of the design, with sharks aboard: the mud pit on the ring and the
## way round it over the wash, the ford in 4L, a van that waits on the slope of the stop at the pass.
const CREEP := 0.10 # m, in 5 s; measured: 0.045, the locked tyres give way by a centimetre a second

func _probe() -> void:
    if not start_game():
        return
    await seconds(0.5)
    await _pit()
    await _ford()
    await _slope()
    print("BUS BENCH ROUTES failures=",failures)
    quit(int(failures!=0))

## The pit is driven as it is, without the eye for bumps.
func ease_to(_i: int) -> float:
    return INF

## Stands the van on the first of the corners.
func enter(corners: PackedVector2Array, how: Dictionary) -> void:
    trace(corners)
    manner = CALM.merged(how,true)
    plan()
    next = 0
    least = 1.0
    leap = 0.0
    wide = 0.0
    await stand()

## Drives to the last corner. Returns the comfort that it takes.
func passage(corners: PackedVector2Array, top: float) -> float:
    await enter(corners,{"top":top})
    bus.care.reset()
    await ticks(2)
    var before := frames
    while here().distance_to(line[-1])>2.0 and frames-before<120*120:
        var at := here()
        drive(line.size()+20)
        await ticks(1)
        watch(at)
    release()
    check(here().distance_to(line[-1])<=2.0 and leap<0.5 and least>upright and wide<ASIDE,"the van comes through (%.2f, %.1f m off the line)" % [least,wide])
    check(riders()>0 and bus.active(),"%d aboard" % riders())
    return 100.0-bus.care.integrity

func board(trim: int, at: String) -> void:
    await take(trim)
    await roll(at)
    for i in 240:
        await ticks(1)
        if bus.locked():
            break
    await exchange()
    await ticks(3)
    check(riders()>0 and bus.care.integrity==100.0,"%d get in at %s" % [riders(),at])

func _pit() -> void:
    await board(1,"lug")
    var through := await passage(ring(-55.0,-46.0,10),20.0/3.6)
    check(through<5.0,"the mud pit at 20 km/h takes %.1f %%" % through)
    var loop_road := PackedVector2Array([Vector2(219,-214),Vector2(240,-219),Vector2(253,-211),Vector2(253,-183)])
    var round_it := await passage(ring(-59.0,-56.0,4)+loop_road+ring(-44.0,-41.0,4),20.0/3.6)
    check(round_it<5.0,"the way round it, under the arch of the wash, %.1f %%" % round_it)
    bus.leave()

func _ford() -> void:
    await board(3,"southbank")
    game.set_mode(2,false)
    var link: Array = game.course.Layout.LINKS[4]
    var loss := await passage(PackedVector2Array([Vector2(461,11),link[3],link[4],link[5],Vector2(458,123)]),10.0/3.6)
    check(game.mode==2 and loss<5.0,"the ford in 4L at 10 km/h takes %.1f %%" % loss)
    game.set_mode(1,false)
    bus.leave()

## The van drives up to the stop and stands with the pedals held by the bus. The exchange is made 5 s long.
func _slope() -> void:
    await take(2)
    var link: Array = game.course.Layout.LINKS[7]
    for season: String in ["summer","winter"]:
        if season=="winter":
            await press("toggle_winter")
            while game.winter.cover<1.0:
                await ticks(1)
        await enter(PackedVector2Array([link[7].lerp(link[8],0.2),link[8],link[9]]),{"gas":1.0}) # up a third
        var goal := 0
        for i in line.size():
            if line[i].distance_to(Routes.STOPS["pass"].park)<line[goal].distance_to(Routes.STOPS["pass"].park):
                goal = i
        for i in 30*120:
            drive(goal)
            await ticks(1)
            if bus.locked():
                break
        release()
        bus._shut_from = 5.0-OPEN
        await ticks(12) # the last centimetres of the way, up to 0.67 m/s
        var from := car.global_position
        var crept := 0.0
        var held := 0
        while bus.locked():
            await ticks(1)
            held += 1
            crept = maxf(crept,car.global_position.distance_to(from))
        check(game.winter.enabled==(season=="winter") and held>=580 and crept<CREEP,"%s: on the slope of the pass the van creeps %.3f m in %.1f s" % [season,crept,held/120.0])
        bus.leave()
