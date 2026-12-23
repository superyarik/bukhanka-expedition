extends "res://tests/bus.gd"
## A whole lap of route 1 as the player has it: the ordinary van in 4H comes to the stop at the cordon, takes the
## sharks, drives round over the map roads and stands at every stop with the right side to the sign until the door is
## shut. Real pedals and steering keys, no recovery. This is the calm manner: such a lap has to be worth three stars.
## Standing at a stop, the lock of the pedals included, takes no comfort.
## tests/bus_bench.gd drives the other manners with the same driver over the same line, tests/bus_lap_routes.gd the
## other routes: it has its own `loop`, route_corners() and ease_to().

## A manner: the top speed, m/s; the braking and the push to the side in a bend that it plans with, m/s²; the least
## press on the brake pedal; the deepest press on the throttle up to PULL; the speed over the trough, m/s.
const CALM := {"top":30.0/3.6,"brake":1.5,"side":1.5,"pedal":0.0,"gas":0.5,"trough":4.5}
## The line, corner by corner. It keeps within half the width of the road (2.85 m) but for two places. At the origin
## the branch to the west lies under the fence and the hut, so the line turns off before them, past the bench of the
## stop, and joins the road at x = -27. At (-400, -45) a house of the northern village stands on the road; the line
## passes it on the inside, up to 7 m off. It also gives way to the firs and the birch on the branch at x = -36, -61
## and -68, which have no collision. At TROUGH the road falls away to the west by a third, so it keeps to the east side.
const ROAD: Array[Vector2] = [Vector2(-1,-28),Vector2(0,-15.5),Vector2(0,-6.5),Vector2(-14,-6.5),Vector2(-24,-3),Vector2(-30,2),Vector2(-38,4.6),Vector2(-52,3),Vector2(-61,2),Vector2(-70,2.2),Vector2(-86,7),Vector2(-143,17),Vector2(-235,48),Vector2(-352.5,70.5),Vector2(-379,4),Vector2(-395,-27),Vector2(-389,-45),Vector2(-389,-91),Vector2(-323,-91),Vector2(-307,-86)]
const RING := Vector2(212.0,254.5) # degrees, from and to
const BACK: Array[Vector2] = [Vector2(-81,-292),Vector2(-55.7,-258.2),Vector2(-46.5,-248.2),Vector2(-44.2,-240.1),Vector2(-40.9,-228.6),Vector2(-36.3,-203.8),Vector2(-23,-159),Vector2(0,-29),Vector2(0,8)]
const TROUGH := Vector2(-48,-243) # only the calm driver slows down for it
const CORNER := 12.0 # m of the line that a bend takes on each side of its corner
const LOOK := Vector2(4.0,0.6) # m, and s of travel: the driver looks this far along the line
const PEDAL := 8.0 # m/s² for the whole brake; on the dirt the wheels give no more than 4
const PULL := 3.0 # m/s, the van has pulled away
const COMFORT := 93.0 # %, 2 under the least measured: 95.1…96.9 with the speed ±1 m/s and the look ±2 m
const ASIDE := 3.5 # m off the line, farthest; measured: 2.5
var time := 400.0 # s for a lap
var upright := 0.85 # least up.y; measured: 0.91
var first := SEED # of the lap: at every stop of it somebody gets in or out
var loop := LOOP # the stops in driving order; the line begins less than 100 m before the first one
var line := PackedVector2Array() # points 1 m apart
var limits := PackedFloat32Array() # m/s at each of them
var stop_at: Array[int] = [] # the points of the stops in the order of the lap
var manner := CALM
var look := LOOK
var next := 0 # point of the line beside the van
var gas := 0.0
var driven := 0.0
var frames := 0
var least := 1.0 # of up.y
var leap := 0.0 # longest way in one frame: a recovery would be a jump
var wide := 0.0

func release() -> void:
    for action in ["Throttle","Brakes","Steer Left","Steer Right"]:
        Input.action_release(action)

func here() -> Vector2:
    return Vector2(car.global_position.x,car.global_position.z)

## A piece of the ring road, the angles in degrees.
func ring(from: float, to: float, count: int) -> PackedVector2Array:
    var points := PackedVector2Array()
    for i in count:
        var a := deg_to_rad(lerpf(from,to,i/(count-1.0)))
        points.append(game.course.LOOP_CENTER+game.course.LOOP_RADII*Vector2(cos(a),sin(a)))
    return points

## The whole line, from a place before the first stop to a place after it at the end of the lap.
func route_corners() -> PackedVector2Array:
    return PackedVector2Array(ROAD)+ring(RING.x,RING.y,18)+PackedVector2Array(BACK)

## The speed for a rough spot at the point `i` of the line, INF elsewhere.
func ease_to(i: int) -> float:
    return manner.trough if line[i].distance_to(TROUGH)<14.0 else INF

## The line of the lap and the points of its stops.
func make_line() -> void:
    trace(route_corners())
    stop_at.clear()
    for id: String in loop+([loop[0]] as Array[String]):
        var best := 0
        for i in range(0 if stop_at.is_empty() else stop_at[-1]+100,line.size() if stop_at.size()!=0 else 100):
            if best==0 or line[i].distance_to(Routes.STOPS[id].park)<line[best].distance_to(Routes.STOPS[id].park):
                best = i
        stop_at.append(best)

## Rounds the corners and puts a point on every metre.
func trace(corners: PackedVector2Array) -> void:
    var curve := Curve2D.new()
    curve.bake_interval = 1.0
    curve.add_point(corners[0])
    for i in range(1,corners.size()-1):
        var back := corners[i-1]-corners[i]
        var on := corners[i+1]-corners[i]
        var from := corners[i]+back.limit_length(minf(CORNER,back.length()*0.5))
        var to := corners[i]+on.limit_length(minf(CORNER,on.length()*0.5))
        curve.add_point(from,Vector2.ZERO,(corners[i]-from)*0.6)
        curve.add_point(to,(corners[i]-to)*0.6)
    curve.add_point(corners[-1])
    line.clear()
    for i in floori(curve.get_baked_length()):
        line.append(curve.sample_baked(i,true))

## How fast the manner goes at each point: its top speed, slower in a bend, and the braking before that.
func plan() -> void:
    limits.resize(line.size())
    for i in line.size():
        var a := line[maxi(i-3,0)]
        var c := line[mini(i+3,line.size()-1)]
        var bend := absf((line[i]-a).angle_to(c-line[i]))/maxf(a.distance_to(c)*0.5,0.1)
        limits[i] = minf(ease_to(i),minf(manner.top,sqrt(manner.side/maxf(bend,0.0001))))
    for i in range(line.size()-2,-1,-1):
        limits[i] = minf(limits[i],sqrt(limits[i+1]*limits[i+1]+2.0*manner.brake))

## Turn from the heading of the van to the point.
func bearing(to: Vector2) -> float:
    var way := to-here()
    var forward := -car.global_basis.z
    return wrapf(atan2(way.x,way.y)-atan2(forward.x,forward.z),-PI,PI)

## One frame along the line, to stand at its point `goal`.
func drive(goal: int) -> void:
    var at := here()
    for i in range(next,mini(next+12,line.size())):
        if at.distance_to(line[i])<=at.distance_to(line[next]):
            next = i
    var speed := car.linear_velocity.length()
    var ahead := look.x+speed*look.y
    var turn := bearing(line[mini(next+roundi(ahead),line.size()-1)])
    # The turn of a circle through the point ahead, against the turn the van already makes.
    var need := 2.0*sin(clampf(turn,-PI*0.5,PI*0.5))/ahead
    var command := need*30.0+(need-car.angular_velocity.y/maxf(speed,2.0))*40.0
    release()
    if absf(command)>0.02:
        Input.action_press("Steer Left" if command>0.0 else "Steer Right",minf(absf(command),1.0))
    var way := (line[mini(next+1,line.size()-1)]-line[next]).normalized()
    var left := goal-next-(at-line[next]).dot(way)
    var soon := next+roundi(speed*0.25)
    var wanted := minf(limits[mini(soon,line.size()-1)],sqrt(2.0*manner.brake*maxf(left-speed*0.2,0.0)))
    if speed>wanted:
        gas = 0.0
        Input.action_press("Brakes",clampf((manner.brake+(speed-wanted)*4.0)/PEDAL,manner.pedal,1.0))
    else:
        gas = move_toward(gas,clampf((wanted-speed)*0.6+0.1,0.0,manner.gas if speed<PULL else 1.0),4.0/120.0)
        Input.action_press("Throttle",maxf(gas,0.05))

func watch(from: Vector2) -> void:
    frames += 1
    driven += from.distance_to(here())
    leap = maxf(leap,from.distance_to(here()))
    least = minf(least,car.global_basis.y.y)
    wide = maxf(wide,here().distance_to(line[next]))

## Drives on until the stop number `k` of the lap is served and the door is shut again.
func serve_stop(k: int) -> void:
    var id: String = loop[k%loop.size()]
    var before: int = bus.run.next
    var running: bool = bus.active()
    var comfort := 100.0
    var since := frames
    while frames<time*120.0 and bus.run.next==before and bus.active()==running:
        var at := here()
        if running:
            comfort = bus.care.integrity
        drive(stop_at[k])
        await ticks(1)
        watch(at)
    release()
    if frames>=time*120.0:
        check(false,"%s: not served, the van is at %s" % [id,here()])
        return
    var aside: float = car.to_local(bus._waits[k%loop.size()]).x
    var off := here().distance_to(Routes.STOPS[id].park)
    Input.action_press("Brakes",0.3)
    var opened: bool = bus.locked()
    while bus.locked():
        await ticks(1)
        frames += 1
    await ticks(48)
    frames += 48
    print("STOP %s: %.1f s, %.1f m from its place, comfort %.1f %%, %d aboard" % [id,(frames-since)/120.0,off,bus.care.integrity,riders()])
    check(opened and aside>1.5 and off<bus.NEAR,"%s: the door opens with the sign %.1f m to the right" % [id,aside])
    check(bus.care.integrity==comfort,"%s: the lock and the exchange take no comfort (%.3f, %.3f)" % [id,comfort,bus.care.integrity])
    check(riders()>0 or not bus.active(),"%s: the van goes on with %d aboard" % [id,riders()])

## From a place before the first stop, standing.
func set_off(how: Dictionary) -> void:
    next = 0
    driven = 0.0
    frames = 0
    least = 1.0
    leap = 0.0
    wide = 0.0
    manner = how
    make_line()
    plan()
    bus.seed = first
    await stand()

## Puts the van on the first point of the line, in the direction of it.
func stand() -> void:
    var nose := line[4]-line[0]
    game._teleport(Vector3(line[0].x,game.course.sample(line[0].x,line[0].y)+0.65,line[0].y),atan2(-nose.x,-nose.y))
    Input.action_press("Brakes")
    await seconds(2.0)
    release()

## Drives the whole lap. Returns the comfort it leaves.
func whole_lap(how: Dictionary) -> float:
    await set_off(how)
    var before := failures # of an earlier lap
    for k in stop_at.size():
        await serve_stop(k)
        if failures>before:
            break
    release()
    check(not bus.active(),"the lap is over at its first stop")
    check(leap<0.5 and least>upright and wide<ASIDE,"no recovery, upright, on the line (%.2f m, %.2f, %.1f m)" % [leap,least,wide])
    return bus.care.integrity

func _probe() -> void:
    if not start_game():
        return
    await seconds(0.5)
    listen()
    var comfort := await whole_lap(CALM)
    await seconds(game.notices.MESSAGE_TIME*2.0)
    var result: String = heard_of("Круг завершён")[0] if not heard_of("Круг завершён").is_empty() else ""
    print("BUS LAP %.0f m in %.1f s, comfort %.1f %%, %d sharks, %.0f stars" % [driven,frames/120.0,comfort,game.logbook.count("bus_sharks"),game.logbook.record("bus/1/stars")])
    check(result.contains("звёзд: 3 из 3") and heard_of("Пропущен").is_empty(),"three stars, no stop is skipped (%s)" % result)
    check(comfort>=COMFORT and game.logbook.record("bus/1/comfort")==floorf(comfort),"a calm lap keeps at least %.0f %% (%.1f)" % [COMFORT,comfort])
    check(game.logbook.record("bus/1/stars")==3.0 and game.logbook.count("bus_laps")==1.0 and game.logbook.count("bus_sharks")>0.0,"the lap is in the logbook")
    check(game.mode==1,"all of it in 4H")
    print("BUS LAP failures=",failures)
    quit(int(failures!=0))
