extends SceneTree
## Drives on the road over the mountain hangar, with the pedals and the steering keys and no recovery:
## -- --run=van | winter | eight | flatbed | carrier | down | edge
## van: the ordinary van in 2H from the gravel before the hangar to the top; winter: in 4H through the blizzard;
## eight and flatbed: the two 8×8; carrier: the van in 4H with the car transporter; down: from the top to the gate
## on the brakes; edge: at a walking pace against the stones of the edge.
const L = preload("res://summit_layout.gd")
const Hangar = preload("res://mountain_hangar_layout.gd")
const CARRIER := 3
const LIMIT := 260.0          # s for a drive
var game: Node3D
var car: Vehicle
var failures := 0
var run := "van"
var line := PackedVector2Array()
var gain := 1.7               # of the steering

func _initialize() -> void:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--run="): run = arg.trim_prefix("--run=")
    _probe.call_deferred()

func check(ok: bool,label: String) -> void:
    print(("PASS " if ok else "FAIL ")+"%s: " % run+label)
    failures += int(not ok)

func ticks(n: int) -> void:
    for i in n: await physics_frame

func flat(v: Vector3) -> Vector2:
    return Vector2(v.x,v.z)

func release() -> void:
    for action in ["Throttle","Brakes","Steer Left","Steer Right","Handbrake"]: Input.action_release(action)

## The way as points 1 m apart: the lane of the hangar, the road, the top.
func way_up() -> void:
    for x in range(434,456): line.append(Vector2(x,lerpf(341.0,L.ROCK.road[0].z,smoothstep(440.0,456.0,x))))
    for p in L.ROCK.road: line.append(flat(p))
    for k in range(1,12): line.append(line[-1].move_toward(L.TOP+Vector2(4,0),1.0))

func ground(at: Vector2,up: float) -> Vector3:
    return Vector3(at.x,game.course.sample(at.x,at.y)+up,at.y)

func put(i: int,way: Vector2) -> void:
    game._teleport(ground(line[i],0.68),atan2(-way.x,-way.y))

func steer_to(at: Vector2,wanted: float) -> void:
    var way := at-flat(car.global_position)
    var forward := -car.global_basis.z
    var adjust := wrapf(atan2(way.x,way.y)-atan2(forward.x,forward.z),-PI,PI)
    release()
    if absf(adjust)>0.015: Input.action_press("Steer Left" if adjust>0.0 else "Steer Right",clampf(absf(adjust)*gain,0.0,1.0))
    var speed := car.linear_velocity.length()
    if speed<wanted: Input.action_press("Throttle",clampf((wanted-speed)*0.8,0.25,1.0))
    elif speed>wanted+0.4: Input.action_press("Brakes",clampf((speed-wanted)*0.35,0.1,0.8))

## Metres to the next hairpin, 0 in one.
func to_turn(i: int) -> float:
    for k in range(i,mini(i+22,line.size()-1)):
        if k>14 and k<line.size()-40 and absf((line[k]-line[k-5]).angle_to(line[k+5]-line[k]))>0.25: return k-i
    return 22.0

func drive(fast: float,slow: float,ahead: int,trailer: RigidBody3D = null) -> void:
    var next := 0
    while next<line.size()-1 and flat(car.global_position).distance_to(line[next+1])<=flat(car.global_position).distance_to(line[next]): next += 1
    var from := next
    var frames := 0
    var gap := -99.0        # of the contact of a wheel from the edge of the road; over 0 it is beside it
    var gap_at := Vector3.ZERO
    var strange := 0
    var least := 1.0
    var fastest := 0.0
    var stuck := 0
    var leap := 0.0
    var air := 0
    var lag := -99.0
    var blind := 0
    var hidden := Vector3.ZERO
    while frames<LIMIT*120.0 and next<line.size()-3:
        var at := flat(car.global_position)
        for step in 4:
            if next<line.size()-1 and at.distance_to(line[next+1])<=at.distance_to(line[next]): next += 1
        steer_to(line[mini(next+ahead,line.size()-1)],lerpf(slow,fast,clampf((to_turn(next)-4.0)/14.0,0.0,1.0)))
        await physics_frame
        frames += 1
        if frames%600==0: print("AT %d s metre %d %s %.1f m/s" % [frames/120,next,car.global_position,car.linear_velocity.length()])
        leap = maxf(leap,at.distance_to(flat(car.global_position)))
        least = minf(least,car.global_basis.y.y)
        var speed := car.linear_velocity.length()
        if frames>240: fastest = maxf(fastest,speed)
        stuck = stuck+1 if speed<0.25 and frames>360 else 0
        if stuck>900: break
        air += int(car.get_wheel_contact_count()<car.wheel_array.size()-2)
        for wheel: Wheel in car.wheel_array:
            if not wheel.is_colliding(): continue
            var p := flat(wheel.last_collision_point)
            var road := L.road_gap(p)
            if road.y>14 and road.y<L.ROCK.road.size()-12:
                if road.x>gap:
                    gap = road.x
                    gap_at = wheel.last_collision_point
                strange += int(wheel.last_collider!=null and String(wheel.last_collider.name)!="SummitRoad")
        if trailer!=null:
            for side: float in [-1.0,1.0]:
                var road := L.road_gap(flat(trailer.global_transform*Vector3(side*1.05,0,0)))
                if road.y>14 and road.y<L.ROCK.road.size()-12: lag = maxf(lag,road.x)
        # The chase camera: over the ground and with the vehicle in sight.
        if frames>60:
            var eye: Vector3 = game.chase.global_position
            if eye.y<game.course.sample(eye.x,eye.z)+0.15 or eye.distance_to(car.global_position)<1.2:
                blind += 1
                hidden = eye
    release()
    Input.action_press("Brakes")
    for t in 480:
        await physics_frame
        if car.linear_velocity.length()<0.3: break
    release()
    Input.action_press("Handbrake")
    await ticks(240)
    var metres := 0.0
    for i in range(from,next): metres += line[i].distance_to(line[i+1])
    print("DRIVE %s %.0f m in %.1f s, %.1f m/s on average, %.1f at most; wheels at most %.2f m from the edge at %s; least up %.3f; %d frames with wheels in the air; trailer %.2f; camera in the rock %d frames %s" % [run,metres,frames/120.0,metres/(frames/120.0),fastest,-gap,gap_at,least,air,-lag,blind,hidden])
    check(next>=line.size()-4 and leap<0.5,"the whole way without a recovery, %.0f m in %.0f s, %d m are left" % [metres,frames/120.0,line.size()-4-next])
    check(gap< -0.25 and strange==0,"every wheel stays on the gravel: %.2f m from its edge at the least, %d touches of something else" % [-gap,strange])
    check(least>0.96,"it never leans dangerously: %.3f" % least)
    check(blind==0,"the camera stays over the rock: %d frames under it, last at %s" % [blind,hidden])
    check(car.linear_velocity.length()<0.3,"the brakes hold it at the end: %.2f m/s" % car.linear_velocity.length())
    if trailer!=null: check(game.trailer_rig.attached==trailer and lag< -0.6,"the trailer comes along on the gravel, %.2f m from its edge" % -lag)

## Straight behind the van, coupled with the key.
func couple(trailer: RigidBody3D,at: Vector2,way: Vector2) -> void:
    var rig: Node3D = game.trailer_rig
    var length: float = rig.LENGTHS[CARRIER]
    var axle: Vector2 = at-way*(length+rig.hitch_offset().z)
    var climb: float = ground(axle+way*length,0.0).y-ground(axle,0.0).y
    trailer.global_transform = Transform3D(Basis(Vector3.UP,atan2(way.x,way.y))*Basis(Vector3.RIGHT,-atan2(climb,length)),ground(axle,rig.PARK_HEIGHT))
    PhysicsServer3D.body_set_state(trailer.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,trailer.global_transform)
    await ticks(2)
    Input.action_press("trailer_hitch")
    await ticks(2)
    Input.action_release("trailer_hitch")
    await ticks(120)

func _probe() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    await ticks(30)
    way_up()
    if run=="eight": game._set_eight_variant(0)
    if run=="flatbed": game._set_eight_variant(1)
    if run=="winter": game.winter.toggle()
    if run not in ["eight","flatbed"]: game.set_mode(1 if run in ["winter","carrier"] else 0,false)
    await ticks(10)
    match run:
        "down":
            line.reverse()
            put(6,(line[10]-line[6]).normalized())
            Input.action_press("Brakes")
            await ticks(120)
            await drive(7.0,4.5,6)
        "edge":
            await against_the_edge()
        "carrier":
            var at := 14
            put(at,(line[at+4]-line[at]).normalized())
            Input.action_press("Brakes")
            await ticks(90)
            var trailer: RigidBody3D = game.trailer_rig.trailers[CARRIER]
            await couple(trailer,line[at],(line[at+4]-line[at]).normalized())
            check(game.trailer_rig.attached==trailer,"the car transporter is coupled before the hangar")
            await drive(7.0,4.0,6,trailer)
        "eight","flatbed":
            gain = 3.0
            put(4,(line[9]-line[4]).normalized())
            await ticks(120)
            await drive(5.5,3.2,6)
        _:
            put(4,(line[9]-line[4]).normalized())
            await ticks(120)
            await drive(9.0,4.5,7)
    release()
    print("SUMMIT DRIVE failures=",failures)
    quit(int(failures>0))

## At 4 m/s and 30 degrees against the outer edge of a leg and of a hairpin: the stones hold it.
func against_the_edge() -> void:
    var tried := 0
    var in_turn := false
    var spread := 0
    for n in 190:
        var where := [30+(n/2)*7,1.0 if n%2==0 else -1.0]
        var i: int = where[0]
        if i>L.ROCK.road.size()-30 or tried>=5: break
        var p := L.ROCK.road[i]
        var way := flat(L.ROCK.road[i+3]-p).normalized()
        var out := Vector2(-way.y,way.x)*float(where[1])
        var rim := flat(p)+out*(L.ROCK.half[i]+3.5)
        var later := flat(L.ROCK.road[i+15])+Vector2(-(flat(L.ROCK.road[i+16]-L.ROCK.road[i+15])).y,flat(L.ROCK.road[i+16]-L.ROCK.road[i+15]).x)*float(where[1])*(L.ROCK.half[i+15]+3.5)
        if p.y-game.course.sample(rim.x,rim.y)<2.0 or L.ROCK.road[i+15].y-game.course.sample(later.x,later.y)<2.0: continue # the hill is there, or soon
        if (tried>=3 and not in_turn and L.ROCK.half[i]<5.9) or i<spread: continue
        in_turn = in_turn or L.ROCK.half[i]>=5.9
        tried += 1
        spread = i+40
        var heading := way.rotated(float(where[1])*PI/6.0)
        game._teleport(ground(flat(p),0.66),atan2(-heading.x,-heading.y))
        await ticks(60)
        car.linear_velocity = Vector3(heading.x,0.0,heading.y)*4.0
        Input.action_press("Throttle",0.5)
        var gap := -99.0
        for t in 420:
            if car.linear_velocity.length()>4.0: Input.action_release("Throttle")
            await physics_frame
            for wheel: Wheel in car.wheel_array: gap = maxf(gap,L.road_gap(flat(wheel.global_position)).x)
        release()
        print("EDGE metre %d side %.0f: wheel up to %.2f m from the edge, at the end %s" % [i,where[1],-gap,car.global_position])
        check(gap<0.0 and absf(car.global_position.y-game.course.sample(car.global_position.x,car.global_position.z))<1.2,"the stones hold the van at metre %d, a wheel came up to %.2f m from the edge" % [i,-gap])
    check(tried==5 and in_turn,"five places tried, one of them in a hairpin: %d" % tried)
