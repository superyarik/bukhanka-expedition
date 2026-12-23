extends SceneTree
## The shark passengers of the bus without the game: the budget of the pool, the queue, the ways in and out,
## the seats on a moving body and "finish at once" at any moment.
const Routes = preload("res://bus_routes.gd")
const PATH := "res://bus_sharks.gd"
const DT := 1.0/120.0
const STOP := {"name":"Тест","park":Vector2(3.0,-4.0),"yaw":0.7,"color":1}
const FAR := Vector3(0.0,0.0,300.0)
var failures := 0
var Sharks: GDScript
var pool: Node3D
var van: RigidBody3D
var body: Node3D

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func run(seconds: float) -> void:
    for i in roundi(seconds/DT):
        pool.step(DT,van)

func ground(at: Vector2) -> Vector3:
    return Vector3(at.x,0.02*at.x,at.y)

func queue(count: int) -> Array:
    var sharks := []
    for i in count:
        sharks.append({"to":i+1,"size":0.60+0.05*i,"color":i+2})
    return sharks

func spots() -> Array:
    return range(4).map(func(i: int) -> Vector3: return ground(Routes.queue_point(STOP,i)))

func exits(i: int) -> Vector3:
    return ground(Sharks.exit_point(STOP,i))

func park_van() -> void:
    van.global_transform = Transform3D(Basis(Vector3.UP,STOP.yaw)*Basis(Vector3.RIGHT,0.05),ground(STOP.park)+Vector3.UP*0.41)

func fresh(count := 3) -> void:
    pool.clear_riders()
    pool.hide_queue()
    park_van()
    pool.show_queue(queue(count),spots(),STOP.yaw)

func in_state(state: int) -> Array:
    return pool.sharks.filter(func(shark: Node3D) -> bool: return shark.state==state)

func on_seat(seat: int) -> Node3D:
    for shark: Node3D in in_state(Sharks.State.SEATED):
        if shark.get_parent()==body and shark.position.distance_to(Routes.SEATS[seat])<0.02:
            return shark
    return null

func flat(a: Vector3, b: Vector3) -> float:
    return Vector2(a.x-b.x,a.z-b.z).length()

func _probe() -> void:
    if ResourceLoader.exists(PATH):
        Sharks = load(PATH)
    if Sharks==null:
        check(false,"the shark passengers exist")
        quit(1)
        return
    van = RigidBody3D.new()
    van.freeze = true
    body = Node3D.new()
    van.add_child(body)
    root.add_child(van)
    pool = Sharks.new()
    root.add_child(pool)
    pool.setup(body)
    _budget()
    _queue()
    _alert()
    _boarding()
    _riding()
    _alighting()
    _exchange()
    _finish()
    _clearing()
    print("BUS_SHARKS failures=",failures)
    pool.queue_free()
    van.queue_free()
    await process_frame
    quit(int(failures!=0))

func _budget() -> void:
    check(Sharks.POOL==10 and pool.sharks.size()==10 and pool.get_child_count()==10,"the pool has 10 sharks")
    check(pool.visible_count()==0,"nobody is seen at first")
    check(pool.triangles()>500 and pool.triangles()<=Sharks.MAX_TRIANGLES,"the light model has %d triangles" % pool.triangles())
    var shapes := 0
    var shadows := 0
    var ranges := 0
    var surfaces := 0
    var coats := {}
    for shark: Node3D in pool.sharks:
        for piece: GeometryInstance3D in shark.find_children("*","GeometryInstance3D",true,false):
            shapes += 1
            surfaces += piece.mesh.get_surface_count()
            shadows += int(piece.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
            ranges += int(piece.visibility_range_end==90.0 and piece.visibility_range_end_margin==5.0)
        coats[shark.coat.get_active_material(0)] = true
    check(shapes==20 and surfaces==20,"two draw calls for a shark: the body and the ribbon")
    check(shadows==0,"no shadows")
    check(ranges==shapes,"all pieces end at 90 m, with 5 m of margin")
    var coat: BaseMaterial3D = coats.keys()[0]
    check(coats.size()==1 and coat.vertex_color_use_as_albedo,"one body material with vertex colours")
    check(pool.find_children("*","Skeleton3D",true,false).is_empty() and pool.find_children("*","AnimationPlayer",true,false).is_empty(),"no skeletons and no players")
    # The same pivot and size as the full model: the two can be swapped.
    var full: Node3D = load("res://art/plush_shark.glb").instantiate()
    var whole: AABB = full.find_children("*","MeshInstance3D",true,false)[0].get_aabb()
    var light: AABB = pool.sharks[0].coat.get_aabb()
    check(light.position.distance_to(whole.position)<0.03 and light.end.distance_to(whole.end)<0.03,"the box of the light model is that of the full one")
    full.free()
    # The ribbon names the stop: it has to go round the body, not inside it.
    var first: Node3D = pool.sharks[0]
    var ring: AABB = first.ribbon.transform*first.ribbon.get_aabb()
    var neck := Vector2.ZERO # the lowest and the highest point of the body there
    for corner in first.coat.mesh.get_faces():
        if absf(corner.x-ring.get_center().x)<0.04 and absf(corner.z)<0.05:
            neck = Vector2(minf(neck.x,corner.y),maxf(neck.y,corner.y))
    check(neck.y>0.1 and ring.position.y<neck.x-0.005 and ring.end.y>neck.y+0.005,"the ribbon goes round the body (%.3f…%.3f around %.3f…%.3f)" % [ring.position.y,ring.end.y,neck.x,neck.y])

func _queue() -> void:
    van.position = FAR
    pool.show_queue(queue(3),spots(),STOP.yaw)
    var there: Array = in_state(Sharks.State.WAITING)
    check(there.size()==3 and pool.visible_count()==3,"three sharks wait")
    var placed := true
    var dressed := true
    for i in 3:
        placed = placed and flat(there[i].global_position,spots()[i])<0.01 and there[i].global_position.y>spots()[i].y
        dressed = dressed and is_equal_approx(there[i].scale.x,0.60+0.05*i) and there[i].ribbon.get_active_material(0).albedo_color.is_equal_approx(Routes.PALETTE[i+2])
    check(placed,"they stand at the places of the queue")
    check(dressed,"each has its size and the ribbon of its stop")
    var side: Vector2 = Routes.side(STOP)
    check((-there[0].global_basis.x.normalized()).dot(Vector3(-side.x,0,-side.y))>0.99,"they look at the road")
    var low := INF
    var high := -INF
    var roll := 0.0
    var apart := false
    for i in 600:
        pool.step(DT,van)
        low = minf(low,there[0].position.y)
        high = maxf(high,there[0].position.y)
        roll = maxf(roll,absf(there[0].rotation.z))
        apart = apart or absf(there[0].rotation.z-there[1].rotation.z)>0.03
    check(absf(high-low-0.12)<0.005 and absf(roll-0.07)<0.005 and apart,"they sway by 6 cm and 0.07 rad, each in its own phase")
    pool.hide_queue()
    check(pool.visible_count()==0 and in_state(Sharks.State.WAITING).is_empty(),"the queue goes away at once")
    pool.show_queue(queue(4),spots(),STOP.yaw)
    pool.show_queue(queue(2),spots(),STOP.yaw)
    check(pool.visible_count()==2,"a new queue replaces the old one")
    pool.hide_queue()

func _alert() -> void:
    van.position = FAR
    pool.show_queue(queue(1),spots(),STOP.yaw)
    run(1.0)
    var shark: Node3D = in_state(Sharks.State.WAITING)[0]
    van.position = shark.position+Vector3(0.0,0.0,31.0)
    run(1.0)
    var before := -shark.global_basis.x.normalized()
    van.position = shark.position+Vector3(0.0,0.0,29.0)
    var tops := 0
    var last := shark.position.y
    var rising := false
    for i in roundi(2.0/DT):
        pool.step(DT,van)
        var up := shark.position.y>last
        tops += int(rising and not up and shark.position.y>spots()[0].y+Sharks.LIFT+0.09)
        rising = up
        last = shark.position.y
    check(before.dot(Vector3.BACK)<0.9 and (-shark.global_basis.x.normalized()).dot(Vector3.BACK)>0.99,"a shark turns to the bus nearer than 30 m")
    check(tops==2,"and hops twice (%d)" % tops)
    pool.hide_queue()

func _boarding() -> void:
    fresh()
    var shark: Node3D = in_state(Sharks.State.WAITING)[0]
    check(pool.board(0,0) and pool.moving(),"a shark goes in")
    check(shark.get_parent()==pool,"it starts in the world")
    var jump := 0.0
    var door := INF
    var last := shark.global_position
    for i in roundi(1.05/DT):
        pool.step(DT,van)
        jump = maxf(jump,shark.global_position.distance_to(last))
        last = shark.global_position
        door = minf(door,body.to_local(last).distance_to(Vector3(0.90,0.77,0.24)))
    check(shark.get_parent()==pool and pool.moving(),"it is still on the way after 1.05 s")
    check(jump<0.2 and door<0.15,"it goes through the door without jumps (%.2f m a frame, %.2f m)" % [jump,door])
    run(0.05+DT)
    check(on_seat(0)==shark and not pool.moving(),"after 1.1 s it sits at its seat, a child of the body")
    check(shark.basis.get_rotation_quaternion().angle_to(Quaternion(Vector3.UP,-PI*0.5))<0.03,"it sits as the taxi passenger does")
    check(shark.position.distance_to(last)>=0.0 and is_equal_approx(shark.scale.x,0.60),"it keeps its size")
    check(not pool.board(0,1) and not pool.board(1,0) and not pool.board(1,3) and not pool.board(7,1),"no way for a shark that has left, to a taken seat or an unknown one")
    fresh()
    for i in 3:
        pool.board(i,i,0.45*i)
    run(1.95)
    check(pool.moving() and pool.seated().size()==2,"three with a step of 0.45 s are not done after 1.95 s")
    run(0.05+DT)
    check(not pool.moving() and pool.seated().keys()==[0,1,2],"and are done after 2.0 s")
    check(on_seat(0)!=null and on_seat(1)!=null and on_seat(2)!=null,"each is at its own seat")
    for i in 3:
        var turn: Quaternion = on_seat(i).basis.get_rotation_quaternion()
        check(turn.angle_to(Quaternion.from_euler(Routes.SEAT_TURNS[i]))<0.02,"seat %d: the shark has the turn of the seat" % i)
        check(is_equal_approx(on_seat(i).scale.x,minf(0.60+0.05*i,Routes.SEAT_SIZES[i])),"seat %d: and its size" % i)
    var nose := -on_seat(2).basis.x.normalized()
    check(nose.y>0.7 and nose.z<-0.25,"the front one sits upright and looks forward")
    pool.clear_riders()
    pool.show_queue(queue(1),spots(),STOP.yaw)
    pool.board(0,2)
    var front: Node3D = in_state(Sharks.State.BOARDING)[0]
    var over := 0.0
    var snap := 0.0 # the largest turn in one frame
    var before := front.global_basis.get_rotation_quaternion()
    for i in roundi(1.1/DT)+1:
        pool.step(DT,van)
        var now := front.global_basis.get_rotation_quaternion()
        if body.to_local(front.global_position).z<-1.05: # the last leg and the first frame on the seat
            snap = maxf(snap,now.angle_to(before))
        before = now
        var at := body.to_local(front.global_position)
        if absf(at.z+1.05)<0.08:
            over = maxf(over,at.y)
    check(over>1.4,"the way to the front seat goes over its back (%.2f m)" % over)
    check(on_seat(2)==front and snap<0.25,"it ends in the pose of the seat without a snap (%.2f rad a frame)" % snap)
    fresh()
    for i in 3:
        pool.board(i,i)
    pool.finish()
    check(pool.seated()[2]=={"to":3,"size":0.70,"color":4},"the list of the seated names the sharks")

func _riding() -> void:
    var rider := on_seat(1)
    var low := INF
    var high := -INF
    for i in 600:
        pool.step(DT,van)
        low = minf(low,rider.position.y)
        high = maxf(high,rider.position.y)
    check(absf(high-low-0.026)<0.003,"a seated shark sways by 1.3 cm")
    van.global_transform = Transform3D(Basis(Vector3.UP,2.0),Vector3(400,20,-90))
    pool.step(DT,van)
    check(on_seat(0)!=null and on_seat(1)==rider and rider.global_position.distance_to(van.global_position)<2.0,"the seated go with a teleport")
    pool.bump()
    var top := 0.0
    for i in roundi(0.25/DT):
        pool.step(DT,van)
        top = maxf(top,rider.position.y-Routes.SEATS[1].y)
    check(top>0.045 and top<0.075,"a bump throws them up by 6 cm (%.3f)" % top)
    pool.step(DT,van)
    check(absf(rider.position.y-Routes.SEATS[1].y)<0.014,"and it ends after 0.25 s")

func _alighting() -> void:
    park_van()
    var rider := on_seat(1)
    check(pool.alight(1,exits(0)) and not pool.seated().has(1) and pool.moving(),"a shark goes out")
    check(not pool.alight(1,exits(0)),"it does not go out twice")
    pool.step(DT,van)
    check(rider.get_parent()==pool and body.to_local(rider.global_position).distance_to(Routes.SEATS[1])<0.05,"it leaves the seat for the world")
    run(1.1)
    check(not pool.moving() and rider.state==Sharks.State.STANDING and flat(rider.global_position,exits(0))<0.01,"after 1.1 s it stands at the sign")
    check(flat(exits(0),ground(Routes.sign_point(STOP)))<2.0,"the way out ends within 2 m of the sign")
    run(2.2)
    check(rider.visible and is_equal_approx(rider.scale.x,0.65),"it stands there in full size for 2.2 s")
    run(0.35)
    check(rider.visible and rider.scale.x<0.4,"then it shrinks")
    run(0.15+DT*2.0)
    check(not rider.visible and rider.state==Sharks.State.FREE and pool.visible_count()==2+in_state(Sharks.State.WAITING).size(),"after 2.7 s it is gone")

## A full bus and a full queue: three out, three in, one stays. The seats are given again at once.
func _exchange() -> void:
    fresh()
    _fill()
    pool.show_queue(queue(4),spots(),STOP.yaw)
    for i in 3:
        check(pool.alight(i,exits(i),0.45*i),"seat %d is told to get out" % i)
    for i in 3:
        check(pool.board(i,i,0.45*(i+3)),"seat %d is given to the next one" % i)
    check(pool.visible_count()==7 and pool.seated().is_empty(),"seven sharks take part")
    var overlap := false
    for i in roundi((0.45*5.0+1.1)/DT)+1:
        pool.step(DT,van)
        for seat in 3:
            var here: int = pool.sharks.filter(func(s: Node3D) -> bool: return s.visible and body.to_local(s.global_position).distance_to(Routes.SEATS[seat])<0.05).size()
            overlap = overlap or here>1
    check(not overlap,"two sharks never share a seat")
    check(not pool.moving() and pool.seated().size()==3 and in_state(Sharks.State.WAITING).size()==1,"six exchanges take 0.45·5 + 1.1 s")
    # The worst case of the design: 3 seated, 3 on the way off, 4 in the next queue.
    pool.clear_riders()
    pool.show_queue(queue(3),spots(),STOP.yaw)
    _fill()
    pool.show_queue(queue(3),spots(),STOP.yaw)
    for i in 3:
        pool.alight(i,exits(i))
        pool.board(i,i)
    run(1.2)
    pool.show_queue(queue(4),spots(),STOP.yaw)
    check(pool.visible_count()==10,"three seated, three leaving and a queue of four fit into the pool (%d)" % pool.visible_count())

func _fill() -> void:
    for i in 3:
        pool.board(i,i)
    pool.finish()

func _finish() -> void:
    var bad := ""
    for tick in range(0,48):
        fresh()
        _fill()
        pool.show_queue(queue(4),spots(),STOP.yaw)
        for i in 2:
            pool.alight(i,exits(i),0.45*i)
            pool.board(i,i,0.45*(i+2))
        run(tick*0.1)
        pool.finish()
        var ok: bool = not pool.moving() and pool.seated().keys()==[0,1,2] and pool.visible_count()==5
        for i in 3:
            ok = ok and on_seat(i)!=null and on_seat(i).transform.is_equal_approx(Transform3D(Basis.from_euler(Routes.SEAT_TURNS[i]).scaled(Vector3.ONE*minf(on_seat(i).record.size,Routes.SEAT_SIZES[i])),on_seat(i).position))
        for shark: Node3D in in_state(Sharks.State.WAITING):
            ok = ok and shark.get_parent()==pool
        for shark: Node3D in in_state(Sharks.State.FREE):
            ok = ok and shark.get_parent()==pool and not shark.visible
        if not ok:
            bad += " %.1f" % (tick*0.1)
    check(bad=="","finish at once works from any moment of an exchange%s" % bad)

func _clearing() -> void:
    pool.clear_riders()
    check(pool.seated().is_empty() and body.get_child_count()==0 and pool.visible_count()==2,"all riders are taken off, the queue stays")
    pool.board(2,0)
    run(0.5)
    pool.clear_riders()
    check(not pool.moving() and pool.visible_count()==1,"a shark on the way is taken off too")
    pool.hide_queue()
    check(pool.visible_count()==0 and pool.get_child_count()==10,"all ten are back in the pool")
