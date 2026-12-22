extends SceneTree
## Every unloading zone can be reached: the ordinary van with the trailer of the route starts on the map road at
## the point nearest to the zone, once in each direction of the road, is driven with the real pedals and steering
## keys, and stands in the zone until the haul is delivered.
const Routes = preload("res://haul_routes.gd")
const SPEED := 4.5 # m/s
const TIME := 60.0 # s for the drive
const MARGIN := 1.5 # m, the axle is this far inside before the driver brakes
const UPRIGHT := 0.85 # least up.y of the van and the trailer, about 32 degrees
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

func ground(at: Vector2, up: float) -> Vector3:
    return Vector3(at.x,game.course.sample(at.x,at.y)+up,at.y)

## Nearest point of all map roads and the direction of that road.
func road_point(to: Vector2) -> Array:
    var best := []
    var gap := INF
    for path: PackedVector2Array in game.course.map_paths():
        for i in path.size()-1:
            var p := Geometry2D.get_closest_point_to_segment(to,path[i],path[i+1])
            if p.distance_to(to)<gap:
                gap = p.distance_to(to)
                best = [p,(path[i+1]-path[i]).normalized()]
    return best

## The van stands at `at` with its nose along `way`, the trailer straight behind it, coupled with the real key.
func set_off(trailer: RigidBody3D, at: Vector2, way: Vector2) -> void:
    release()
    var yaw := atan2(way.x,way.y)
    game._teleport(ground(at,0.65),yaw+PI)
    Input.action_press("Brakes")
    await ticks(90)
    var length: float = rig.LENGTHS[int(trailer.get_meta("kind"))]
    var axle: Vector2 = at-way*(length+rig.hitch_offset().z)
    # The road climbs, so the drawbar follows the ground too.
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
    if absf(adjust)>0.03:
        Input.action_press("Steer Left" if adjust>0.0 else "Steer Right",clampf(absf(adjust)*1.6,0.0,1.0))
    var speed := car.linear_velocity.length()
    if speed<SPEED:
        Input.action_press("Throttle",clampf(SPEED-speed,0.25,1.0))
    elif speed>SPEED+1.0:
        Input.action_press("Brakes",0.4)

func approach(route: Dictionary, label: String, at: Vector2, way: Vector2) -> void:
    var trailer: RigidBody3D = rig.trailers[route["kind"]]
    var key := "haul/%s" % route["id"]
    var center: Vector2 = route["center"]
    game.logbook._cfg.set_value("records",key,0.0)
    rig.detach()
    rig.park_home(trailer)
    await ticks(5)
    await set_off(trailer,at,way)
    check(rig.attached==trailer,"%s: coupled on the road at %s" % [label,at])
    var beyond := center+(center-at).normalized()*14.0
    var least := 1.0
    var bend := 0.0
    var arrived := false
    var frames := 0
    var driven := 0.0
    var bend_at := at
    var pitch := 0.0
    var pitch_at := at
    while frames<TIME*120.0 and not arrived:
        var to_center := center-flat(car.global_position)
        steer_to(center if to_center.length()>6.0 and to_center.dot(center-at)>0.0 else beyond)
        var before := flat(car.global_position)
        await ticks(1)
        frames += 1
        driven += before.distance_to(flat(car.global_position))
        if absf(rig._bend(trailer))>bend:
            bend_at = flat(car.global_position)
        if absf(car.global_basis.z.y)>pitch:
            pitch = absf(car.global_basis.z.y)
            pitch_at = flat(car.global_position)
        least = minf(least,minf(car.global_basis.y.y,trailer.global_basis.y.y))
        bend = maxf(bend,absf(rig._bend(trailer)))
        arrived = Routes.inside(center,route["yaw"],Routes.ZONE_SIZE-Vector2.ONE*MARGIN*2.0,flat(trailer.global_position))
    release()
    Input.action_press("Brakes")
    await ticks(360)
    release()
    var left: float = game.hauls.care(route["kind"]).integrity
    print("HARD %s: %.0f m driven, largest bend with the van at %s, slope up to %.0f %% at %s" % [label,driven,bend_at,100.0*pitch/sqrt(1.0-pitch*pitch),pitch_at])
    print("APPROACH %s: %.1f s, axle %.1f m from the centre, van at %s, least up %.2f, bend %.0f°, cargo %.1f %%" % [label,frames/120.0,flat(trailer.global_position).distance_to(center),flat(car.global_position),least,rad_to_deg(bend),left])
    check(arrived and rig.attached==trailer and Routes.inside(center,route["yaw"],Routes.ZONE_SIZE,flat(trailer.global_position)),"%s: the axle stands in the zone" % label)
    check(least>UPRIGHT and bend<rig.REVERSE_STOP_ANGLE,"%s: nothing tips or folds" % label)
    check(game.logbook.record(key)>=1.0,"%s: delivered with %.0f stars" % [label,game.logbook.record(key)])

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
    for route: Dictionary in Routes.TRAILER_ROUTES:
        var road := road_point(route["center"])
        for way: float in [1.0,-1.0]:
            await approach(route,"%s %s" % [route["id"],"along" if way>0.0 else "against"],road[0],road[1]*way)
    print("HAUL APPROACH failures=",failures)
    quit(int(failures!=0))
