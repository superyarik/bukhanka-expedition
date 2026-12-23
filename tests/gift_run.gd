extends SceneTree
## The whole gift run as the player has it: the flatbed 8×8 is taken in the mountain hangar with the real key, driven
## over the map roads to the town and to its three stops in the order the game names them. Real pedals and steering
## keys, no recovery. The driver goes slowly over the places that he knows to be rough: a careful player gets two stars
## or more.
const Routes = preload("res://haul_routes.gd")
const FLATBED := 1
const SPEED := 6.5 # m/s on the road
const TOWN_SPEED := 5.0
const TURN_SPEED := 2.5
const BRAKING := 1.0 # m/s², before a rough spot
const LOOK := Vector2(4.0,1.1) # m, and s of travel: the driver looks this far along the line
const TIME := 420.0 # s for the whole run
const STUCK := 10.0 # s without a move
const MARGIN := 1.5 # m, the vehicle is this far inside before the driver brakes
const UPRIGHT := 0.8 # least up.y
## 87.7…99.5 % with the road speed and the look ahead changed by 1 m/s and 2 m (2026-12-23), so three stars are not sure.
const CARGO := 70.0
## Out of the hangar, down the branch and the expedition route, round the hut at its start with room to spare, over
## the western spur, where the line keeps uphill because the ground drops away south of (-240, 45), and
## across the ring road to the northern street of the town.
const ROAD: Array[Vector2] = [Vector2(478,341),Vector2(443,341),Vector2(430,338),Vector2(425,312),Vector2(418,302.3),Vector2(401,301),Vector2(339,291),Vector2(235,286),Vector2(156,270),Vector2(90,263),Vector2(12,268)]
const EXPEDITION := Vector2(256.0,24.0) # z of the route, from and to
const SPUR: Array[Vector2] = [Vector2(0,4),Vector2(-1,-6),Vector2(-6,-11),Vector2(-12,-11.5),Vector2(-19,-7),Vector2(-28,-1),Vector2(-42,3),Vector2(-75,5),Vector2(-143,17),Vector2(-205,42),Vector2(-222,51),Vector2(-236,55.5),Vector2(-255,56),Vector2(-285,57.5),Vector2(-340,67),Vector2(-352,63),Vector2(-379,4),Vector2(-394,-27)]
## Places a careful driver knows and takes slowly: x and z, m around them, m/s.
const ROUGH: Array[Vector4] = [
    Vector4(104,264,8,4.0),Vector4(-6,-11,8,3.0),Vector4(-36,2,5,3.0),Vector4(-96,9,6,4.0),Vector4(-236,55,15,3.5)
]
## The last points before each stop.
const STREETS: Array = [
    [Vector2(-389.5,-38),Vector2(-389,-53),Vector2(-396,-60.8)],
    [Vector2(-424,-61.3),Vector2(-430,-68),Vector2(-430,-117),Vector2(-424,-123.7)],
    []
]
var game: Node3D
var car: Vehicle
var failures := 0
var frames := 0
var driven := 0.0
var least := 1.0
var leap := 0.0 # longest way in one frame: a recovery would be a jump
var wide := 0.0

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func press(action: String) -> void:
    Input.action_press(action)
    await ticks(2)
    Input.action_release(action)

func release() -> void:
    for action in ["Throttle","Brakes","Steer Left","Steer Right"]:
        Input.action_release(action)

func here() -> Vector2:
    return Vector2(car.global_position.x,car.global_position.z)

## Points 1 m apart.
func dense(corners: PackedVector2Array) -> PackedVector2Array:
    var line := PackedVector2Array()
    for i in corners.size()-1:
        var steps := maxi(1,ceili(corners[i].distance_to(corners[i+1])))
        for j in steps:
            line.append(corners[i].lerp(corners[i+1],float(j)/steps))
    line.append(corners[-1])
    return line

func way_to_town() -> PackedVector2Array:
    var corners := PackedVector2Array(ROAD)
    var z := EXPEDITION.x
    while z>=EXPEDITION.y:
        var p: Vector3 = game.course.point_at(z)
        corners.append(Vector2(p.x,p.z))
        z -= 4.0
    corners.append_array(PackedVector2Array(SPUR))
    return corners

## Turn from the heading of the vehicle to the point.
func bearing(to: Vector2) -> float:
    var way := to-here()
    var forward := -car.global_basis.z
    return wrapf(atan2(way.x,way.y)-atan2(forward.x,forward.z),-PI,PI)

## The speed for this place: `limit`, or less at a rough spot and on the way to it, for gentle braking.
func careful(limit: float) -> float:
    for spot in ROUGH:
        var left := maxf(here().distance_to(Vector2(spot.x,spot.y))-spot.z,0.0)
        limit = minf(limit,sqrt(spot.w*spot.w+2.0*BRAKING*left))
    return limit

func drive(line: PackedVector2Array, next: int, limit: float) -> void:
    var speed := car.linear_velocity.length()
    var ahead := LOOK.x+speed*LOOK.y
    var turn := bearing(line[mini(next+roundi(ahead),line.size()-1)])
    # The turn of a circle through the point ahead, against the turn the vehicle already makes.
    var need := 2.0*sin(clampf(turn,-PI*0.5,PI*0.5))/ahead
    var command := need*30.0+(need-car.angular_velocity.y/maxf(speed,2.0))*40.0
    # Slower before a bend: the line farther ahead turns away from the vehicle.
    var bend := maxf(absf(turn),absf(bearing(line[mini(next+roundi(ahead*2.0),line.size()-1)])))
    var wanted := lerpf(careful(limit),TURN_SPEED,clampf(bend*1.6,0.0,1.0))
    release()
    if absf(command)>0.02:
        Input.action_press("Steer Left" if command>0.0 else "Steer Right",minf(absf(command),1.0))
    if speed<wanted:
        Input.action_press("Throttle",clampf(wanted-speed,0.25,1.0))
    elif speed>wanted+0.7:
        Input.action_press("Brakes",0.4)

## Along the line and past its end until the vehicle stands well inside the stop, then the brakes until it is served.
## The leg in the town begins at the point `town` of the line: from there on the game has to lead to this stop.
func visit(number: int, line: PackedVector2Array, town: int) -> void:
    var stop: Dictionary = Routes.GIFT_STOPS[number]
    var center: Vector2 = stop["center"]
    var left: int = game.hauls._gift_stops.size()
    var from := [frames,driven]
    var next := 0
    var led := false
    var arrived := false
    var stood := 0
    while frames<TIME*120.0 and stood<STUCK*120.0 and not arrived:
        var at := here()
        for i in range(next,mini(next+12,line.size())):
            if at.distance_to(line[i])<=at.distance_to(line[next]):
                next = i
        if not led and next>=town:
            led = true
            check(game.hauls.target()==center,"the game leads to stop %d from %s, %.0f m away" % [number+1,at,at.distance_to(center)])
        drive(line,next,TOWN_SPEED if game.course.town_asphalt(at.x,at.y) else SPEED)
        await ticks(1)
        frames += 1
        var now := here()
        driven += at.distance_to(now)
        stood = stood+1 if car.linear_velocity.length()<0.1 else 0
        leap = maxf(leap,at.distance_to(now))
        least = minf(least,car.global_basis.y.y)
        wide = maxf(wide,now.distance_to(line[next]))
        if frames%2400==0:
            print("ON THE WAY %.0f s, %.0f m, at %s, %.1f m/s, cargo %.1f %%" % [frames/120.0,driven,now,car.linear_velocity.length(),game.hauls.gift_care.integrity])
        arrived = Routes.inside(center,stop["yaw"],Routes.GIFT_ZONE_SIZE-Vector2(1.0,MARGIN*2.0),now)
    check(led and game.hauls.target()==center,"and still does at stop %d" % (number+1))
    release()
    Input.action_press("Brakes")
    var waited := 0
    while waited<600 and game.hauls._gift_stops.size()==left:
        await ticks(1)
        waited += 1
    frames += waited
    await ticks(2)
    print("STOP %d: %.0f m in %.1f s, stands at %s, %.1f m from the centre, %.1f s to stop and unload, cargo %.1f %%" % [number+1,driven-from[1],(frames-from[0])/120.0,here(),here().distance_to(center),waited/120.0,game.hauls.gift_care.integrity])
    check(arrived and game.hauls._gift_stops.size()==left-1,"stop %d is reached and served" % (number+1))

func _probe() -> void:
    for old in ["user://logbook-test.cfg","user://logbook-test.cfg.tmp"]:
        if FileAccess.file_exists(old):
            DirAccess.remove_absolute(old)
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    await ticks(40)
    # In front of the parked flatbed, as after the drive to the hangar.
    var bay: Transform3D = game.mountain_fleet.exit_transform(FLATBED)
    game._teleport(bay.origin,bay.basis.get_euler().y)
    Input.action_press("Brakes")
    await ticks(120)
    await press("garage_swap")
    await ticks(120)
    check(car.eight_by_eight_variant==FLATBED and game.hauls.hud().begins_with("ГРУЗ 100 %"),"the flatbed is taken in the hangar (%s)" % game.hauls.hud())
    var way := way_to_town()
    way.insert(0,here())
    for number in Routes.GIFT_STOPS.size():
        var stop: Dictionary = Routes.GIFT_STOPS[number]
        if number>0:
            way = PackedVector2Array([here()])
        var town := dense(way).size()-1
        way.append_array(PackedVector2Array(STREETS[number]))
        way.append(stop["center"])
        way.append(stop["center"]+(stop["center"]-way[-2]).normalized()*14.0)
        await visit(number,dense(way),town)
    release()
    Input.action_press("Brakes")
    await ticks(400)
    release()
    print("GIFT RUN %.0f m in %.1f s, cargo %.1f %%, stars %.0f, least up %.2f, up to %.1f m off the line" % [driven,frames/120.0,game.hauls.gift_care.integrity,game.logbook.record("haul/gifts"),least,wide])
    check(least>UPRIGHT and leap<0.5,"without tipping and without a recovery (%.2f, %.2f m)" % [least,leap])
    check(game.message.text.begins_with("Все подарки доставлены"),"delivered (%s)" % game.message.text)
    check(game.hauls.gift_care.integrity>=CARGO and game.logbook.record("haul/gifts")>=2.0,"%.0f stars" % game.logbook.record("haul/gifts"))
    print("GIFT RUN failures=",failures)
    quit(int(failures!=0))
