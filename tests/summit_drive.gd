extends SceneTree
## Drives on the road over the mountain hangar, with the pedals and the steering keys and no recovery:
## -- --run=van | winter | eight | flatbed | carrier | down | edge | rescue | flight | view
## van: the ordinary van in 2H from the gravel before the hangar to the top; winter: in 4H through the blizzard;
## eight and flatbed: the two 8×8; carrier: the van in 4H with the car transporter; down: from the top to the gate
## on the brakes; edge: at a walking pace against the stones of the edge; rescue: R and the fall into the ground;
## flight: off the top and back, against the wall over the gate and over the rock; view: how far one sees on the
## top and at its foot, and the light and the snow of the far body (-- --mobile-quality too).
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
        "rescue":
            await rescued()
        "flight":
            await flown()
        "view":
            await seen()
        "carrier":
            var at := 14
            put(at,(line[at+4]-line[at]).normalized())
            Input.action_press("Brakes")
            await ticks(90)
            var trailer: RigidBody3D = game.trailer_rig.trailers[CARRIER]
            await couple(trailer,line[at],(line[at+4]-line[at]).normalized())
            check(game.trailer_rig.attached==trailer,"the car transporter is coupled before the hangar")
            await drive(7.0,4.0,6,trailer)
            await turn_round(trailer)
        "eight","flatbed":
            gain = 3.0
            put(4,(line[9]-line[4]).normalized())
            await ticks(120)
            await drive(5.5,3.2,6)
        _:
            put(4,(line[9]-line[4]).normalized())
            await ticks(120)
            await drive(9.0,4.5,7)
            if run=="van":
                check(game.found_places.has("summit") and game.found_places.size()<=3,"the top is found on arrival: %s" % [game.found_places.keys()])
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

## Once round on the top with the transporter and out again, without reversing.
func turn_round(trailer: RigidBody3D) -> void:
    release()
    var ring := PackedVector2Array()
    for k in 60: # to the left round the middle of the top, then towards the road
        var a := PI-TAU*k/60.0*0.97
        ring.append(L.TOP+Vector2(cos(a),sin(a))*12.5)
    for p: int in range(0,30,2): ring.append(flat(L.ROCK.road[L.ROCK.road.size()-1-p]))
    var next := 0
    var wide := 0.0
    var frames := 0
    while next<ring.size()-2 and frames<100*120:
        while next<ring.size()-2 and flat(car.global_position).distance_to(ring[next])<5.0: next += 1
        steer_to(ring[next],3.2)
        await physics_frame
        frames += 1
        for p: Vector2 in [flat(car.global_position),flat(trailer.global_position)]:
            if L.road_gap(p).x>0.0: wide = maxf(wide,p.distance_to(L.TOP))
    release()
    print("TURN round on the top in %.0f s, up to %.1f m from its middle" % [frames/120.0,wide])
    check(next>=ring.size()-2 and wide<L.TOP_RADIUS-1.5 and game.trailer_rig.attached==trailer,"it turns round on the top and stands before the way down, up to %.1f m from the middle" % wide)

func press(action: String) -> void:
    Input.action_press(action)
    await ticks(2)
    Input.action_release(action)
    await ticks(2)

func stands() -> bool:
    return car.get_wheel_contact_count()==car.wheel_array.size() and car.global_basis.y.y>0.95

## Of the falls; -- --every=13 takes one in 13 metres of the whole road.
func metres() -> Array:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--every="): return range(12,L.ROCK.road.size()-12,int(arg.trim_prefix("--every=")))
    return [93,106,152,L.turns()[1].first+12,425,478,656]

## It stands on the road for a while and then falls over the edge. It lies there, or rolls over its wheels, for much longer
## than it takes to remember a place, and R brings it back onto the road.
func fall(i: int) -> void:
    var p := L.ROCK.road[i]
    game._teleport(p+Vector3.UP*0.66,atan2(-L.heading(i).x,-L.heading(i).y))
    Input.action_press("Handbrake")
    await ticks(420)
    var before := car.global_position
    check(game.last_safe.distance_to(before)<0.5,"where it stands on the road at metre %d is remembered" % i)
    var out := 1.0 if lowest(i,1.0)<lowest(i,-1.0) else -1.0
    var over := L.beside(i,out*(L.ROCK.half[i]+1.8))
    car.global_position = Vector3(over.x,maxf(p.y,game.course.sample(over.x,over.y))+0.9,over.y)
    PhysicsServer3D.body_set_state(car.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,car.global_transform)
    car.linear_velocity = Vector3(over.x-p.x,0,over.y-p.z).normalized()*4.0
    release()
    var under := -99.0
    for t in 720: # 6 s
        await physics_frame
        under = maxf(under,game.course.sample(car.global_position.x,car.global_position.z)-car.global_position.y)
    var fell := p.y-car.global_position.y
    var lies := car.global_position
    await back_on_the_road("over the edge at metre %d, %.1f m down" % [i,fell],i)
    print("RESCUE metre %d: fell %.1f m to %s, at most %.1f m in the rock, back at %s" % [i,fell,lies,under,car.global_position])
    check(under<1.0 and (fell>1.5 or metres().size()>7),"it lies %.1f m lower, not in the rock" % fell)

## Off the road on the inner side of the first hairpin: over the shoulder and down to the leg below.
func off_the_inner_side() -> void:
    for i: int in [150,153,156]:
        var way := L.heading(i)
        var inward := way.orthogonal()*(-1.0 if L.beside(i,1.0).distance_to(L.beside(i+12,0.0))<L.beside(i,-1.0).distance_to(L.beside(i+12,0.0)) else 1.0)
        game._teleport(L.ROCK.road[i]+Vector3.UP*0.66,atan2(-inward.x,-inward.y))
        Input.action_press("Handbrake")
        await ticks(330)
        release()
        for t in 900:
            await physics_frame
            if car.linear_velocity.length()<4.0: Input.action_press("Throttle",0.6)
            else: Input.action_release("Throttle")
        release()
        print("INNER metre %d: to %s, %.1f m from the edge" % [i,car.global_position,L.road_gap(flat(car.global_position)).x])
        await back_on_the_road("off the inner side at metre %d" % i,i)

func back_on_the_road(from: String,i: int) -> void:
    await press("reset_car")
    Input.action_press("Handbrake")
    await ticks(150)
    var gap := L.road_gap(flat(car.global_position))
    check(stands() and gap.x<-1.2,"%s: R brings it back upright onto the road, at metre %d (%.1f m from the edge)" % [from,int(gap.y),gap.x])

## Of the ground beside metre `i`.
func lowest(i: int,side: float) -> float:
    var low := INF
    for off: float in [4.0,7.0,10.0]:
        var p := L.beside(i,side*(L.ROCK.half[i]+off))
        low = minf(low,game.course.sample(p.x,p.y))
    return low

## Over the edge with the car transporter: a second later R brings both back onto the road, one behind the other.
func fall_with_the_trailer(i: int) -> void:
    var rig: Node = game.trailer_rig
    var trailer: RigidBody3D = rig.trailers[CARRIER]
    var way := L.heading(i)
    game._teleport(L.ROCK.road[i]+Vector3.UP*0.66,atan2(-way.x,-way.y))
    Input.action_press("Handbrake")
    await ticks(90)
    await couple(trailer,flat(L.ROCK.road[i]),way)
    await ticks(360)
    check(rig.attached==trailer and game.last_safe_towed==trailer and trailer.global_position.distance_to(game.last_safe_trailer.origin)<0.5,"at metre %d the place of the transporter is remembered with that of the van" % i)
    var out := 1.0 if lowest(i,1.0)<lowest(i,-1.0) else -1.0
    var aside := L.beside(i,out*(L.ROCK.half[i]+2.5))-L.beside(i,0.0)
    for body: RigidBody3D in [car,trailer]:
        body.global_position += Vector3(aside.x,1.2,aside.y)
        PhysicsServer3D.body_set_state(body.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,body.global_transform)
        body.linear_velocity = Vector3(aside.x,0,aside.y).normalized()*3.0
    release()
    await ticks(120)
    await back_on_the_road("over the edge with the transporter at metre %d" % i,i)
    var gap: Vector3 = rig.tongue(trailer)-rig.ball()
    var at := trailer.global_position
    print("TOWED metre %d: the transporter at %s, %.1f m from the edge, drawbar %.2f m from the ball" % [i,at,L.road_gap(flat(at)).x,gap.length()])
    check(rig.attached==null and trailer.global_basis.y.y>0.95 and L.road_gap(flat(at)).x<0.0 and absf(at.y-game.course.sample(at.x,at.z))<1.0 and rig.can_hook(trailer),"the transporter stands behind the van on the road and can be coupled")
    release()

## A trailer that lies on the rock or hangs over its road goes home when the van has driven away; one on the road stays.
func left_on_the_rock() -> void:
    var rig: Node = game.trailer_rig
    var trailer: RigidBody3D = rig.trailers[CARRIER]
    var i := 300
    var road: Vector3 = L.ROCK.road[i]
    var out := 1.0 if lowest(i,1.0)<lowest(i,-1.0) else -1.0
    var ledge := L.beside(i,out*(L.ROCK.half[i]+5.0))
    for place: Array in [["on the road",road+Vector3.UP*0.58,false],["in the air over the road",road+Vector3.UP*3.0,true],["beside the road",Vector3(ledge.x,game.course.sample(ledge.x,ledge.y)+0.58,ledge.y),true]]:
        for haul in game.hauls._hauls:
            if haul.trailer==trailer: haul.state = game.hauls.State.ON_WAY
        trailer.global_transform = Transform3D(Basis.IDENTITY,place[1])
        PhysicsServer3D.body_set_state(trailer.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,trailer.global_transform)
        game._teleport(Vector3(0,game.course.sample(0,200)+0.66,200),PI)
        await ticks(60)
        check(rig.at_home(trailer)==place[2],"a transporter left %s %s" % [place[0],"is brought home" if place[2] else "stays there"])

func rescued() -> void:
    for i: int in metres(): await fall(i)
    await off_the_inner_side()
    for i: int in [106,425]: await fall_with_the_trailer(i)
    await left_on_the_rock()
    # Under the surface of the rock: back by itself.
    var last := car.global_position
    car.global_position -= Vector3.UP*12.0
    PhysicsServer3D.body_set_state(car.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,car.global_transform)
    await ticks(200)
    check(car.global_position.distance_to(last)<1.0 and stands(),"from under the rock it comes back by itself")
    # In the hangar the rock over the roof does not count: nothing throws the van out, and R leaves it inside.
    release()
    for k in 2:
        var bay: Transform3D = Hangar.slot_transform(0) if k==0 else Hangar.root_transform()*Transform3D(Basis.IDENTITY,Vector3(0,0,-7))
        for parked: StaticBody3D in game.mountain_fleet.parked: parked.process_mode = Node.PROCESS_MODE_DISABLED
        game._teleport((Hangar.root_transform()*Vector3(0,0,-4.0-7.0*k))+Vector3.UP*0.66,Hangar.YAW)
        Input.action_press("Handbrake")
        await ticks(420)
        var inside := car.global_position
        await press("reset_car")
        await ticks(150)
        check(stands() and car.global_position.distance_to(inside)<1.0 and car.global_position.y<Hangar.FLOOR_TOP+1.0,"in the vault R leaves it on the floor, %.1f m behind the gate" % (4.0+7.0*k))
    # N takes it to the start, as everywhere.
    await press("new_run")
    await ticks(120)
    check(car.global_position.y<30.0 and stands(),"N goes to the start of the ride: %s" % car.global_position)

func land() -> bool:
    release()
    for a in ["flight_up","flight_down"]: Input.action_release(a)
    await press("toggle_flight")
    for t in 2400:
        await physics_frame
        if not game.flight.active: break
    await ticks(150)
    return not game.flight.active

func seen() -> void:
    var far: ShaderMaterial = game.course.get_node("Summit/FarBody").mesh.surface_get_material(0)
    await ticks(30)
    var day: Vector3 = far.get_shader_parameter("sun_light")
    var start: float = game.chase.far
    game._teleport(ground(L.TOP,0.7),PI/2.0)
    await ticks(60)
    var top: float = game.chase.far
    var drawn := func() -> int: return game.course.get_node("SummitRoad").find_children("*","MeshInstance3D",false,false).filter(func(part: MeshInstance3D) -> bool: return part.visible).size()
    var all: int = drawn.call()
    game._teleport(ground(line[4],0.7),Hangar.YAW)
    await ticks(60)
    check(all==L.ROCK.chunks.size() and drawn.call()==1,"before the gate one chunk of the rock is drawn, from the top all %d" % all)
    check(is_equal_approx(start,L.VIEW) and is_equal_approx(top,game.flight_far) and is_equal_approx(game.chase.far,L.VIEW),
        "the camera sees %.0f m at the start, %.0f m on the top and %.0f m at the gate; in flight it is %.0f m" % [start,top,game.chase.far,game.flight_far])
    var cut: Array = (game.course.get_node("SummitRoad").find_children("*","MeshInstance3D",false,false)+[game.course.get_node("Summit/FarBody"),game.course.get_node("Summit/SummitSigns")]).filter(func(part: MeshInstance3D) -> bool: return part.visibility_range_end>0.0)
    check(cut.is_empty(),"no part of the rock goes out of sight by its distance: %s" % [cut])
    game.day_night.toggle()
    await ticks(240)
    var night: Vector3 = far.get_shader_parameter("sun_light")
    check(day.x>0.5 and night.x<day.x*0.3,"the far body has the light of the scene: the sun %.2f by day, %.2f by night" % [day.x,night.x])
    game.day_night.toggle()
    game.winter.toggle()
    await ticks(900)
    check(game.winter.cover>0.2 and is_equal_approx(far.get_shader_parameter("snow_cover"),game.winter.cover),"and its snow: %.2f" % game.winter.cover)
    game.winter.toggle()
    await ticks(240)
    check(far.get_shader_parameter("snow_cover")==0.0,"which melts again")

## The rock over the hall of the hangar.
func roof(x: float,z: float) -> float:
    var ray := PhysicsRayQueryParameters3D.create(Vector3(x,L.TOP_Y+20.0,z),Vector3(x,L.FLOOR+8.0,z),1)
    ray.exclude = [car.get_rid()]
    return game.get_world_3d().direct_space_state.intersect_ray(ray).position.y

func flown() -> void:
    game._teleport(ground(L.TOP,0.7),PI/2.0)
    await ticks(200)
    check(stands() and game.flight.can_start(),"the van stands on the top and may take off")
    await press("toggle_flight")
    await ticks(420)
    var flew: bool = game.flight.active and game.flight.altitude()>1.5
    var back := await land()
    check(flew and back and stands() and absf(car.global_position.y-L.TOP_Y-0.5)<0.2,"it takes off from the top and lands on it again")
    # A landing on the road, between the hairpins.
    var i: int = (L.turns()[0].last+L.turns()[1].first)/2
    game._teleport(L.ROCK.road[i]+Vector3.UP*0.68,atan2(-L.heading(i).x,-L.heading(i).y))
    await ticks(120)
    await press("toggle_flight")
    await ticks(420)
    back = await land()
    check(back and stands() and L.road_gap(flat(car.global_position)).x<-1.0,"and lands on the road as well")
    # With the engines out onto the level rock over the hall: there sample() is the floor of the hall, 28 m lower.
    game._teleport(Vector3(488.5,roof(488.5,340)+0.7,340),-PI/2.0)
    await ticks(120)
    await press("toggle_flight")
    Input.action_press("flight_up")
    for t2 in 2400:
        await physics_frame
        if car.global_position.y>L.FLOOR+45.0: break
    Input.action_release("flight_up")
    await ticks(120)
    await press("flight_cut_engines")
    for t2 in 1800:
        await physics_frame
        if not game.flight.active: break
    await ticks(120)
    print("DROP over the hall: flies %s, at %s, the rock there at %.1f" % [game.flight.active,car.global_position,roof(car.global_position.x,car.global_position.z)])
    check(not game.flight.active and stands() and absf(car.global_position.y-roof(car.global_position.x,car.global_position.z)-0.5)<0.5,"with the engines out it lands on the rock over the hall")
    # Low over the apron at full speed against the wall, beside the gate.
    for z: float in [326.0,356.0]:
        game._teleport(ground(Vector2(448,z),0.7),Hangar.YAW)
        await ticks(120)
        await press("toggle_flight")
        await ticks(300)
        Input.action_press("Throttle")
        var deepest := -99.0
        var at := Vector3.ZERO
        for t in 1500:
            await physics_frame
            var p := car.global_position
            var deep: float = game.course.sample(p.x,p.z)-p.y
            if deep>deepest:
                deepest = deep
                at = p
            if p.x>680.0: break
        print("FLIGHT from z %.0f to %s, deepest %.2f m under the surface at %s, altitude %.1f" % [z,car.global_position,deepest,at,game.flight.altitude()])
        check(game.flight.active and deepest<1.2,"against the wall over the gate it never gets into the rock: %.2f m at the most" % deepest)
        Input.action_release("Throttle")
        game.flight.stop()
        await ticks(30)
    # Over the whole rock.
    game._teleport(ground(Vector2(440,341),0.7),Hangar.YAW)
    await ticks(120)
    await press("toggle_flight")
    Input.action_press("flight_up")
    for t in 9000:
        await physics_frame
        if car.global_position.y>L.TOP_Y+8.0: break
    Input.action_release("flight_up")
    check(car.global_position.y>L.TOP_Y+7.0,"it climbs over the top: %.0f m" % car.global_position.y)
