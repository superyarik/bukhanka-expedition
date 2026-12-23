extends SceneTree
## Regression bench of the cargo integrity: real drives over the smooth start and over the diagonal bumps with the
## boat trailer and on the flatbed 8×8, and standing still. The constants come from the real routes, see
## cargo_care.gd. Run with --fixed-fps 120.
const Care = preload("res://cargo_care.gd")
const DT := 1.0/120.0
const BOAT := 2
const FLATBED := 1
const SMOOTH := Vector2(5.0,60.0) # z of the start and of the end
const BUMPS := Vector2(145.0,203.0)
const LANE := 2.5 # m, farthest from the centre line that still is on the bumps
## Steering: s of travel to look ahead, gain of the turn to the point ahead, gain of the missing turn.
const VAN_DRIVER: Array[float] = [1.8,30.0,80.0]
const EIGHT_DRIVER: Array[float] = [2.2,30.0,40.0] # skid steering answers later
const EIGHT_SPEED := 20.0/3.6 # m/s over the bumps; at 25 km/h the 8×8 leaves the lane in some drives
const DRIVE_TIME := 40.0 # s, longest drive over a section
var game: Node3D
var car: Vehicle
var care := Care.new()
var driver := VAN_DRIVER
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

func place(z: float) -> void:
    release()
    game._teleport(game.course.point_at(z)+Vector3.UP*0.65,game.course.yaw_at(z))

func move_trailer(trailer: RigidBody3D, pose: Transform3D) -> void:
    trailer.global_transform = pose
    PhysicsServer3D.body_set_state(trailer.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,pose)

## Puts the boat trailer behind the van and couples it with the real key.
func couple(z: float) -> RigidBody3D:
    var rig: Node3D = game.trailer_rig
    var boat: RigidBody3D = rig.trailers[BOAT]
    place(z)
    Input.action_press("Brakes")
    await ticks(120)
    var forward := -car.global_basis.z
    var facing := Basis(Vector3.UP,atan2(forward.x,forward.z))
    var ball: Vector3 = rig.ball()
    var length: float = rig.LENGTHS[BOAT]
    move_trailer(boat,Transform3D(facing,ball-facing.z*length))
    await ticks(2)
    Input.action_press("trailer_hitch")
    await ticks(2)
    Input.action_release("trailer_hitch")
    await ticks(120)
    check(rig.attached==boat,"the boat is coupled at z=%.0f" % z)
    return boat

## Keeps the van on the centre line with the steering keys.
func steer() -> void:
    var forward := -car.global_basis.z
    var ahead := 4.0+car.linear_velocity.length()*driver[0]
    var to: Vector3 = game.course.point_at(car.position.z+ahead)-car.position
    var turn := wrapf(atan2(to.x,to.z)-atan2(forward.x,forward.z),-PI,PI)
    # The turn of a circle through the point ahead, against the turn the van already makes.
    var speed := maxf(car.linear_velocity.length(),2.0)
    var need := 2.0*sin(turn)/ahead
    var command := need*driver[1]+(need-car.angular_velocity.y/speed)*driver[2]
    Input.action_release("Steer Left")
    Input.action_release("Steer Right")
    if absf(command)>0.02:
        Input.action_press("Steer Left" if command>0.0 else "Steer Right",minf(absf(command),1.0))

func observe(body: RigidBody3D) -> void:
    await physics_frame
    care.step(DT,body.linear_velocity,body.global_basis.y)

## Drives until the body with the cargo passes `end`, then brakes if asked. The throttle holds
## `limit` m/s, or is full without it. Returns the loss.
func drive(label: String, body: RigidBody3D, end: float, brake: bool, limit := INF) -> float:
    release()
    care.reset()
    var top := 0.0
    var aside := 0.0
    var frames := 0
    while body.global_position.z<end and frames<DRIVE_TIME/DT:
        steer()
        Input.action_press("Throttle",clampf(0.5+limit-car.linear_velocity.length(),0.0,1.0))
        await observe(body)
        frames += 1
        top = maxf(top,car.linear_velocity.length())
        aside = maxf(aside,absf(car.position.x-game.course.point_at(car.position.z).x))
    var passed := body.global_position.z>=end
    var seconds := frames*DT
    if brake:
        Input.action_release("Throttle")
        Input.action_press("Brakes")
        frames = 0
        while car.linear_velocity.length()>0.3 and frames<10.0/DT:
            steer()
            await observe(body)
            frames += 1
        passed = passed and car.linear_velocity.length()<=0.3
    release()
    var loss: float = 100.0-care.integrity
    print("BENCH %s: loss %.2f, %.1f s, top %.1f km/h, %.2f m off the centre line" % [label,loss,seconds,top*3.6,aside])
    check(passed and aside<=LANE,"%s: drove the whole section within %.1f m of the centre line" % [label,LANE])
    return loss

func _probe() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    await ticks(60)
    var bay: Transform3D = game.trailer_rig.trailers[BOAT].global_transform

    var boat := await couple(SMOOTH.x)
    care.reset()
    for i in roundi(30.0/DT):
        await observe(boat)
    var parked: float = 100.0-care.integrity
    print("BENCH E parked: loss %.2f" % parked)
    check(parked==0.0,"E: 30 s of standing take nothing (%.2f)" % parked)

    var loss := await drive("A boat, smooth",boat,SMOOTH.y,true)
    check(loss==0.0,"A: full throttle with the boat on the smooth road takes nothing (%.2f)" % loss)

    boat = await couple(BUMPS.x)
    loss = await drive("B boat, bumps",boat,BUMPS.y,false)
    # 11.1…22.7 over 21 tiny changes of steering (2026-12-23): the limit leaves room for a changed scene.
    check(loss>=9.0,"B: full throttle with the boat over the bumps takes at least 9 (%.2f)" % loss)

    place(SMOOTH.x)
    move_trailer(boat,bay) # uncoupled, it would stand in the way of the 8×8
    game._set_eight_variant(FLATBED)
    driver = EIGHT_DRIVER
    place(SMOOTH.x)
    await ticks(120)
    loss = await drive("C flatbed 8×8, smooth",car,SMOOTH.y,true)
    check(loss==0.0,"C: full throttle on the flatbed 8×8 on the smooth road takes nothing (%.2f)" % loss)

    place(BUMPS.x)
    await ticks(120)
    loss = await drive("D flatbed 8×8, bumps",car,BUMPS.y,false,EIGHT_SPEED)
    # 4.9…8.3 over the same changes.
    check(loss>=4.0,"D: the flatbed 8×8 over the bumps takes at least 4 (%.2f)" % loss)

    print("CARGO BENCH failures=",failures)
    quit(int(failures!=0))
