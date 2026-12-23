extends SceneTree
## The whole boat haul as the player has it: the ordinary van in 4H takes the boat in its bay with the real key, turns
## on the yard, follows the map roads to the ford and stands in the zone until the delivery; then it uncouples the boat
## and drives off until the boat is back in its bay. Real pedals and steering keys, no recovery. The driver goes slowly
## over the places that he knows to be rough: such a haul has to be worth three stars.
const Routes = preload("res://haul_routes.gd")
const BOAT := 2
const SPEED := 7.0 # m/s on the road
const TURN_SPEED := 2.5
const BRAKING := 1.0 # m/s², before a rough spot
const LOOK := 6.0 # m, or 1 s of travel if that is more: the driver looks this far along the line
const TIME := 200.0 # s for the drive to the zone
const STUCK := 10.0 # s without a move
const UPRIGHT := 0.9 # least up.y of the van
const CARGO := 90.0
## A turn on the yard past the trailers to its way out, the ring road, the descent and the road to the ford.
const ROAD: Array[Vector2] = [Vector2(232,372),Vector2(236,380),Vector2(244,382),Vector2(249,376),Vector2(246,367),Vector2(239,358),Vector2(238,347),Vector2(236,333),Vector2(228,313),Vector2(226,293),Vector2(235,286),Vector2(330,290.5),Vector2(341,284),Vector2(344.5,272),Vector2(349.2,251),Vector2(353.1,230),Vector2(356.1,208),Vector2(358.3,187),Vector2(361,173),Vector2(372,167),Vector2(424,159),Vector2(433,155),Vector2(462,118),Vector2(476,108.7)]
## Places a careful driver knows and takes slowly: x and z, m around them, m/s.
const ROUGH: Array[Vector4] = [
    Vector4(345,268,24,3.0),Vector4(358,190,10,3.0),Vector4(382,165,14,3.0),Vector4(442,143,8,3.5)
]
## Back to the road without the boat.
const AWAY: Array[Vector2] = [Vector2(501,79),Vector2(507,84),Vector2(505,95),Vector2(494,104),Vector2(476,110),Vector2(462,118),Vector2(433,155),Vector2(424,159),Vector2(372,167)]
var game: Node3D
var car: Vehicle
var rig: Node3D
var boat: RigidBody3D
var failures := 0
var next := 0 # point of the line beside the van
var driven := 0.0
var least := 1.0
var leap := 0.0 # longest way in one frame: a recovery would be a jump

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

func flat(v: Vector3) -> Vector2:
    return Vector2(v.x,v.z)

## Points 1 m apart.
func dense(corners: PackedVector2Array) -> PackedVector2Array:
    var line := PackedVector2Array()
    for i in corners.size()-1:
        var steps := maxi(1,ceili(corners[i].distance_to(corners[i+1])))
        for j in steps:
            line.append(corners[i].lerp(corners[i+1],float(j)/steps))
    line.append(corners[-1])
    return line

## Turn from the heading of the van to the point.
func bearing(to: Vector2) -> float:
    var way := to-flat(car.global_position)
    var forward := -car.global_basis.z
    return wrapf(atan2(way.x,way.y)-atan2(forward.x,forward.z),-PI,PI)

## The speed for this place: `limit`, or less at a rough spot and on the way to it, for gentle braking.
func careful(limit: float) -> float:
    for spot in ROUGH:
        var left := maxf(flat(car.global_position).distance_to(Vector2(spot.x,spot.y))-spot.z,0.0)
        limit = minf(limit,sqrt(spot.w*spot.w+2.0*BRAKING*left))
    return limit

## One frame along the line.
func drive(line: PackedVector2Array) -> void:
    var at := flat(car.global_position)
    for i in range(next,mini(next+12,line.size())):
        if at.distance_to(line[i])<=at.distance_to(line[next]):
            next = i
    var speed := car.linear_velocity.length()
    var ahead := maxf(LOOK,speed)
    var turn := bearing(line[mini(next+roundi(ahead),line.size()-1)])
    # The turn of a circle through the point ahead, against the turn the van already makes.
    var need := 2.0*sin(clampf(turn,-PI*0.5,PI*0.5))/ahead
    var command := need*30.0+(need-car.angular_velocity.y/maxf(speed,2.0))*80.0
    # Slower before a bend: the line farther ahead turns away from the van.
    var bend := maxf(absf(turn),absf(bearing(line[mini(next+roundi(ahead*2.0),line.size()-1)])))
    var wanted := lerpf(careful(SPEED),TURN_SPEED,clampf(bend*1.6,0.0,1.0))
    release()
    if absf(command)>0.02:
        Input.action_press("Steer Left" if command>0.0 else "Steer Right",minf(absf(command),1.0))
    if speed<wanted:
        Input.action_press("Throttle",clampf(wanted-speed,0.25,1.0))
    elif speed>wanted+0.5:
        Input.action_press("Brakes",0.3)
    await ticks(1)
    var now := flat(car.global_position)
    driven += at.distance_to(now)
    leap = maxf(leap,at.distance_to(now))
    least = minf(least,car.global_basis.y.y)

func _probe() -> void:
    for old in ["user://logbook-test.cfg","user://logbook-test.cfg.tmp"]:
        if FileAccess.file_exists(old):
            DirAccess.remove_absolute(old)
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    rig = game.trailer_rig
    boat = rig.trailers[BOAT]
    await ticks(40)
    # In front of the drawbar, as after backing up to it.
    var bay := flat(boat.global_position)
    var stand: Vector2 = bay+Vector2(0.0,rig.LENGTHS[BOAT]+rig.hitch_offset().z)
    game._teleport(Vector3(stand.x,game.course.sample(stand.x,stand.y)+0.65,stand.y),PI)
    Input.action_press("Brakes")
    await ticks(120)
    await press("trailer_hitch")
    await ticks(120)
    var route: Dictionary = Routes.TRAILER_ROUTES[BOAT]
    var center: Vector2 = route["center"]
    var care = game.hauls.care(BOAT)
    check(rig.attached==boat and rig.at_home(boat) and game.mode==1 and game.hauls.target()==center,"coupled in the bay in 4H, the haul runs (%s)" % game.haul_label.text)
    var way := PackedVector2Array([flat(car.global_position)])
    way.append_array(PackedVector2Array(ROAD))
    way.append(center)
    way.append(center+Vector2(sin(route["yaw"]),cos(route["yaw"]))*14.0)
    var line := dense(way)
    var frames := 0
    var stood := 0
    var arrived := false
    while frames<TIME*120.0 and stood<STUCK*120.0 and not arrived and rig.attached==boat:
        await drive(line)
        frames += 1
        stood = stood+1 if car.linear_velocity.length()<0.1 else 0
        if frames%2400==0:
            print("ON THE WAY %.0f s, %.0f m, at %s, %.1f m/s, cargo %.1f %%" % [frames/120.0,driven,flat(car.global_position),car.linear_velocity.length(),care.integrity])
        arrived = Routes.inside(center,route["yaw"],Routes.ZONE_SIZE-Vector2(2.0,3.0),flat(boat.global_position))
    release()
    Input.action_press("Brakes")
    var waited := 0
    while waited<600 and game.logbook.record("haul/boat")==0.0:
        await ticks(1)
        waited += 1
    await ticks(330) # the message may wait for its turn
    var cargo: float = care.integrity
    print("BOAT RUN %.0f m in %.1f s, cargo %.1f %%, stars %.0f, least up %.2f, stands at %s, boat %.1f m from the centre" % [driven,(frames+waited)/120.0,cargo,game.logbook.record("haul/boat"),least,flat(car.global_position),flat(boat.global_position).distance_to(center)])
    check(arrived and rig.attached==boat and game.mode==1,"the zone is reached in 4H with the boat")
    check(least>UPRIGHT and leap<0.5,"without tipping and without a recovery (%.2f, %.2f m)" % [least,leap])
    check(game.message.text.begins_with("Доставлено: Лодка"),"delivered (%s)" % game.message.text)
    check(cargo>=CARGO and game.logbook.record("haul/boat")==3.0,"%.0f stars" % game.logbook.record("haul/boat"))

    await press("trailer_hitch")
    await ticks(30)
    release()
    check(rig.attached==null,"the boat is uncoupled in the zone")
    way = PackedVector2Array([flat(car.global_position)])
    way.append_array(PackedVector2Array(AWAY))
    line = dense(way)
    next = 0
    frames = 0
    var left := flat(boat.global_position)
    var far := 0.0
    while frames<60*120 and not rig.at_home(boat):
        far = left.distance_to(flat(car.global_position))
        await drive(line)
        frames += 1
    release()
    Input.action_press("Brakes")
    check(rig.at_home(boat) and absf(far-game.hauls.RETURN_DISTANCE)<2.0 and leap<0.5,"the boat goes home when the van is %.0f m away, after %.0f s" % [far,frames/120.0])
    await ticks(330)
    release()
    check(game.message.text==route["returned"],"and the game says so (%s)" % game.message.text)
    print("BOAT HAUL failures=",failures)
    quit(int(failures!=0))
