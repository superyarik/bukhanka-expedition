extends SceneTree
## The way into the quarry that the hint of the kart haul names: the ordinary van in 4H with the kart starts on the
## ring road outside the rim, leaves it south of the quarry, goes round the steep rim and delivers. Real pedals and
## steering keys, no recovery.
const Routes = preload("res://haul_routes.gd")
const KART := 1
const SPEED := 6.0 # m/s
const AHEAD := 6 # m, the driver looks this far along the line
const TIME := 150.0 # s for the drive
const UPRIGHT := 0.9 # least up.y of the van
const RING_Z: Array[float] = [215.0,230.0,245.0,258.0,268.0] # on the ring road, z grows to the north
const DETOUR: Array[Vector2] = [Vector2(-352,279),Vector2(-376,280),Vector2(-424,288),Vector2(-448,304),Vector2(-476,320),Vector2(-488,344),Vector2(-484,368),Vector2(-472,392),Vector2(-456,408),Vector2(-438,424)]
var game: Node3D
var car: Vehicle
var rig: Node3D
var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func release() -> void:
    for action in ["Throttle","Brakes","Steer Left","Steer Right"]:
        Input.action_release(action)

func flat(v: Vector3) -> Vector2:
    return Vector2(v.x,v.z)

## On the real mesh, which differs from `sample` on this slope.
func ground(at: Vector2, up: float) -> Vector3:
    var level: float = game.course.sample(at.x,at.y)
    var hit := game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x,level+20.0,at.y),Vector3(at.x,level-10.0,at.y),0xFFFFFFFF,[car.get_rid()]))
    return Vector3(at.x,hit["position"].y+up,at.y)

## The whole way as points 1 m apart.
func way_in(route: Dictionary) -> PackedVector2Array:
    var corners := PackedVector2Array()
    for z in RING_Z:
        var up: float = (z-game.course.LOOP_CENTER.y)/game.course.LOOP_RADII.y
        corners.append(Vector2(game.course.LOOP_CENTER.x-game.course.LOOP_RADII.x*sqrt(1.0-up*up),z))
    corners.append_array(PackedVector2Array(DETOUR))
    var center: Vector2 = route["center"]
    corners.append(center)
    corners.append(center+Vector2(sin(route["yaw"]),cos(route["yaw"]))*14.0)
    var line := PackedVector2Array()
    for i in corners.size()-1:
        var steps := ceili(corners[i].distance_to(corners[i+1]))
        for j in steps:
            line.append(corners[i].lerp(corners[i+1],float(j)/steps))
    return line

func road_gap(at: Vector2) -> float:
    var gap := INF
    for path: PackedVector2Array in game.course.map_paths():
        for i in path.size()-1:
            gap = minf(gap,at.distance_to(Geometry2D.get_closest_point_to_segment(at,path[i],path[i+1])))
    return gap

## The van stands at `at` with its nose along `way`, the kart straight behind it, coupled with the real key.
func set_off(trailer: RigidBody3D, at: Vector2, way: Vector2) -> void:
    var yaw := atan2(way.x,way.y)
    game._teleport(ground(at,0.65),yaw+PI)
    Input.action_press("Brakes")
    await ticks(90)
    var length: float = rig.LENGTHS[KART]
    var axle: Vector2 = at-way*(length+rig.hitch_offset().z)
    var climb: float = ground(axle+way*length,0.0).y-ground(axle,0.0).y
    trailer.global_transform = Transform3D(Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-atan2(climb,length)),ground(axle,rig.PARK_HEIGHT))
    PhysicsServer3D.body_set_state(trailer.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,trailer.global_transform)
    await ticks(2)
    Input.action_press("trailer_hitch")
    await ticks(2)
    Input.action_release("trailer_hitch")
    await ticks(200)
    release()

func steer_to(at: Vector2) -> void:
    var way := at-flat(car.global_position)
    var forward := -car.global_basis.z
    var adjust := wrapf(atan2(way.x,way.y)-atan2(forward.x,forward.z),-PI,PI)
    release()
    if absf(adjust)>0.02:
        Input.action_press("Steer Left" if adjust>0.0 else "Steer Right",clampf(absf(adjust)*1.6,0.0,1.0))
    var wanted := lerpf(SPEED,3.5,clampf(absf(adjust)*1.5,0.0,1.0))
    var speed := car.linear_velocity.length()
    if speed<wanted:
        Input.action_press("Throttle",clampf(wanted-speed,0.25,1.0))
    elif speed>wanted+1.0:
        Input.action_press("Brakes",0.4)

func _probe() -> void:
    for old in ["user://logbook-test.cfg","user://logbook-test.cfg.tmp"]:
        if FileAccess.file_exists(old):
            DirAccess.remove_absolute(old)
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    rig = game.trailer_rig
    await ticks(40)
    var route: Dictionary = Routes.TRAILER_ROUTES.filter(func(r: Dictionary) -> bool: return r["id"]=="kart")[0]
    var kart: RigidBody3D = rig.trailers[KART]
    var line := way_in(route)
    game.set_mode(1,false)
    await set_off(kart,line[0],(line[4]-line[0]).normalized())
    var start := flat(car.global_position)
    check(rig.attached==kart and road_gap(start)<3.0 and start.distance_to(route["center"])>150.0,"coupled on the ring road at %s, %.1f m from its line" % [start,road_gap(start)])
    var next := 0
    var frames := 0
    var driven := 0.0
    var leap := 0.0 # longest way in one frame: a recovery would be a jump
    var towed := true
    var least := 1.0
    var climb := 0.0
    var climb_at := start
    var wide := 0.0
    var left_road := Vector2.INF
    var arrived := false
    while frames<TIME*120.0 and not arrived and towed:
        var at := flat(car.global_position)
        while next<line.size()-1 and at.distance_to(line[next+1])<=at.distance_to(line[next]):
            next += 1
        steer_to(line[mini(next+AHEAD,line.size()-1)])
        await ticks(1)
        frames += 1
        var now := flat(car.global_position)
        driven += at.distance_to(now)
        leap = maxf(leap,at.distance_to(now))
        towed = rig.attached==kart
        least = minf(least,car.global_basis.y.y)
        wide = maxf(wide,now.distance_to(line[next]))
        if -car.global_basis.z.y>climb:
            climb = -car.global_basis.z.y
            climb_at = now
        if left_road==Vector2.INF and road_gap(now)>6.0:
            left_road = now
        arrived = Routes.inside(route["center"],route["yaw"],Routes.ZONE_SIZE-Vector2(3.0,3.0),flat(kart.global_position))
    release()
    Input.action_press("Brakes")
    await ticks(360)
    release()
    var cargo: float = game.hauls.care(KART).integrity
    print("QUARRY %.0f m driven in %.1f s, cargo %.1f %%, steepest uphill %.0f %% at %s, least up of the van %.3f, up to %.1f m off the line, left the road at %s, van at %s" % [driven,frames/120.0,cargo,100.0*climb/sqrt(1.0-climb*climb),climb_at,least,wide,left_road,flat(car.global_position)])
    check(arrived and towed and leap<0.5 and game.mode==1,"the zone is reached in 4H without a recovery")
    check(least>UPRIGHT,"the van never tips (%.3f)" % least)
    check(game.message.text.begins_with("Доставлено: Кросскарт"),"delivered (%s)" % game.message.text)
    check(cargo>=90.0 and game.logbook.record("haul/kart")==3.0,"%.0f stars with %.1f %% of the cargo" % [game.logbook.record("haul/kart"),cargo])
    print("HAUL QUARRY failures=",failures)
    quit(int(failures!=0))
