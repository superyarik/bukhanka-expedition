extends SceneTree
## Bus stops without the game: the eight requirements for the place of a stop (section 3.2 of the design) on the
## real terrain with its colliders and props, and the look of a built stop. The clearance check follows taxi_access.
const Routes = preload("res://bus_routes.gd")
const Taxi = preload("res://shark_taxi.gd")
const Mobile = preload("res://mobile_quality.gd")
const ART := "res://bus_stop_art.gd"
const SHARKS := "res://bus_sharks.gd"
const NEAR := 34.0 # m around `park` where props are looked at
const LANE_EDGE := 1.5 # m, half of the van's corridor
const TREE_PARTS := 234 # trunks, cones and crowns within NEAR of a stop

class CapturedTerrain extends "res://expedition_terrain.gd":
    var nearby: Array[Dictionary] = []
    var tree_parts := 0 # of `nearby`: the trees are not in `_entries`, the forest keeps them
    func _flush() -> void:
        for batch: Array in _entries.values():
            var kind: String = batch[0]
            var mesh: Mesh = _prop[kind]
            for item: Array in batch[1]:
                var xf: Transform3D = item[0]
                keep(kind,xf*mesh.get_aabb())
        var others := nearby.size()
        for part: Array in _forest.all_parts():
            keep(part[0],part[1]*(_prop[part[0]] as Mesh).get_aabb())
        tree_parts = nearby.size()-others
        super._flush()
    func keep(kind: String, bounds: AABB) -> void:
        var at := Vector2(bounds.get_center().x,bounds.get_center().z)
        for stop: Dictionary in Routes.STOPS.values():
            if at.distance_squared_to(stop.park)<NEAR*NEAR:
                nearby.append({"bounds":bounds,"kind":kind,"at":at})
                return

var failures := 0
var course: CapturedTerrain
var drawn: Callable # the ground under the wheels
var worst := {} # requirement -> [value, stop]

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func note(what: String, value: float, id: String, low := false) -> void:
    if not worst.has(what) or (value<worst[what][0] if low else value>worst[what][0]):
        worst[what] = [value,id]

func height(at: Vector2) -> float:
    return course.sample(at.x,at.y)

func _probe() -> void:
    course = CapturedTerrain.new()
    root.add_child(course)
    current_scene = course
    await physics_frame
    await physics_frame
    # Pieces that do not go through the batches: pavilion parts, gates, the yard. The ground itself is larger.
    for piece: MeshInstance3D in course.find_children("*","MeshInstance3D",true,false):
        var bounds := piece.global_transform*piece.get_aabb()
        if maxf(bounds.size.x,bounds.size.z)<20.0:
            course.keep(piece.name,bounds)
    check(course.nearby.size()>100,"the props around the stops are known (%d)" % course.nearby.size())
    # A new form of a tree changes this count: take the new one only with the trees still in the check.
    check(course.tree_parts==TREE_PARTS,"the trees around the stops are among them (%d parts of %d)" % [course.tree_parts,TREE_PARTS])
    for id: String in Routes.STOPS:
        _clearance(id,Routes.STOPS[id])
        _slopes(id,Routes.STOPS[id])
        _distances(id,Routes.STOPS[id])
    _neighbours()
    for what: String in worst:
        print("WORST %s: %.3f at %s" % [what,worst[what][0],worst[what][1]])
    if ResourceLoader.exists(ART):
        _look()
    else:
        check(false,"the look of a stop exists")
    print("BUS_STOPS failures=",failures)
    quit(int(failures!=0))

## Requirement 1, and the same for the places where the sharks and the furniture stand.
func _clearance(id: String, stop: Dictionary) -> void:
    var hits := {}
    for tick in range(-20,21):
        _overlaps(hits,stop,Vector2(0.0,tick*0.5),Vector3(3.0,1.88,4.87),1.14)
    for tick in range(3,floori(Routes.CURB*2.0)+1):
        _overlaps(hits,stop,Vector2(tick*0.5,0.0),Vector3(0.82,0.85,0.85),0.53)
    check(hits.is_empty(),"%s: 1. the lane and the walk to the door are clear %s" % [id,hits.keys()])
    var stand := {}
    for i in 4:
        _overlaps(stand,stop,Vector2(Routes.CURB,Routes.QUEUE_STEP*i),Vector3(0.82,0.85,0.85),0.53)
    _overlaps(stand,stop,Vector2(Routes.CURB,0.0),Vector3(0.2,2.3,1.7),1.25)
    _overlaps(stand,stop,Vector2(Routes.CURB,-1.7),Vector3(0.5,0.6,1.4),0.4)
    if ResourceLoader.exists(SHARKS):
        var sharks: GDScript = load(SHARKS)
        for i in 3:
            var way: Vector2 = sharks.exit_point(stop,i)-stop.park
            _overlaps(stand,stop,way.rotated(stop.yaw),Vector3(0.82,0.85,0.85),0.53)
    check(stand.is_empty(),"%s: the sign, the bench, the queue and the way out are clear %s" % [id,stand.keys()])

## `local` is x to the right of the van and z behind it.
func _overlaps(into: Dictionary, stop: Dictionary, local: Vector2, size: Vector3, up: float) -> void:
    var at: Vector2 = stop.park+local.rotated(-stop.yaw)
    var box := BoxShape3D.new()
    box.size = size
    var query := PhysicsShapeQueryParameters3D.new()
    query.shape = box
    query.transform = Transform3D(Basis(Vector3.UP,stop.yaw),Vector3(at.x,height(at)+up,at.y))
    for hit: Dictionary in course.get_world_3d().direct_space_state.intersect_shape(query,24):
        if hit.collider.is_in_group("SceneryCollision"):
            into["collider@%.1v" % hit.collider.global_position] = true
    var bounds: AABB = query.transform*AABB(-size*0.5,size)
    for prop: Dictionary in course.nearby:
        if bounds.intersects(prop.bounds):
            into["%s@%.1v" % [prop.kind,prop.at]] = true

func _slopes(id: String, stop: Dictionary) -> void:
    var back := Vector2(sin(stop.yaw),cos(stop.yaw))
    var step := 0.0
    for tick in range(-20,20):
        step = maxf(step,absf(height(stop.park+back*tick*0.5)-height(stop.park+back*(tick+1)*0.5)))
    check(step<0.19,"%s: 2. steps along the lane are under 0.19 m (%.3f)" % [id,step])
    note("2. step along the lane, m",step,id)
    var along := absf(height(stop.park+back*8.0)-height(stop.park-back*8.0))/16.0
    check(along<=0.12,"%s: 3. the lane climbs up to 12 %% (%.1f)" % [id,along*100.0])
    note("3. slope of the lane, %",along*100.0,id)
    var post: Vector2 = Routes.sign_point(stop)
    var across := 0.0 # the steepest half metre between the lane and the sign
    for tick in range(floori(LANE_EDGE*2.0),floori(Routes.CURB*2.0)):
        var piece: Vector2 = Routes.side(stop)*0.5
        across = maxf(across,absf(height(stop.park+piece*tick)-height(stop.park+piece*(tick+1)))/0.5)
    var drop := absf(height(post)-height(stop.park))
    check(across<=0.18 and drop<=0.75,"%s: 4. the way to the sign climbs up to 18 %% and 0.75 m (%.1f, %.2f)" % [id,across*100.0,drop])
    note("4. slope to the sign, %",across*100.0,id)
    note("4. height to the sign, m",drop,id)

func _distances(id: String, stop: Dictionary) -> void:
    var post: Vector2 = Routes.sign_point(stop)
    var axis := minf(course.Layout.route_distance(post),course._road_distance(post))
    axis = minf(axis,_to_map_road(post))
    check(axis>=4.5,"%s: 5. the sign is 4.5 m or more from the axis of any road (%.2f)" % [id,axis])
    note("5. sign to the axis of a road, m",axis,id,true)
    var road := _to_map_road(stop.park)
    check(road<=3.0,"%s: 6. the van stands within 3 m of a road of the map (%.2f)" % [id,road])
    note("6. park to a road of the map, m",road,id)
    var taxi := INF
    for other: Dictionary in Taxi.STOPS:
        var side := Vector2(cos(other.yaw),-sin(other.yaw))
        taxi = minf(taxi,post.distance_to(other.park+side*other.curb))
    check(taxi>=10.0,"%s: 8. the sign is 10 m or more from a taxi pavilion (%.1f)" % [id,taxi])
    note("8. sign to a taxi pavilion, m",taxi,id,true)

func _to_map_road(at: Vector2) -> float:
    var best := INF
    for line: PackedVector2Array in course.map_paths():
        for i in line.size()-1:
            best = minf(best,at.distance_to(Geometry2D.get_closest_point_to_segment(at,line[i],line[i+1])))
    return best

func _neighbours() -> void:
    for route: Dictionary in Routes.ROUTES:
        for i in route.stops.size():
            var id: String = route.stops[i]
            var next: String = route.stops[(i+1)%route.stops.size()]
            var apart: float = Routes.STOPS[id].park.distance_to(Routes.STOPS[next].park)
            check(apart>=100.0,"route %d: 7. %s and %s are 100 m or more apart (%.0f)" % [route.number,id,next,apart])
            note("7. neighbours on a route, m",apart,"%s–%s" % [id,next],true)

func _look() -> void:
    var art: GDScript = load(ART)
    drawn = art.ground_of(course)
    var nobody: Array[Node] = []
    var shaded := 0 # pieces that keep a shadow on a phone
    var frames := {} # materials of all stops
    for id: String in Routes.STOPS:
        var stop: Dictionary = Routes.STOPS[id]
        var built: Node3D = art.make(stop,Routes.routes_of(id),drawn)
        course.add_child(built)
        var meshes := built.find_children("*","MeshInstance3D",true,false)
        var labels := built.find_children("*","Label3D",true,false)
        check(meshes.size()<=8 and labels.size()==2,"%s: %d meshes and %d labels" % [id,meshes.size(),labels.size()])
        check(built.find_children("*","CollisionObject3D",true,false).is_empty() and built.find_children("*","CollisionShape3D",true,false).is_empty(),"%s: nothing to run into" % id)
        Mobile.limit_far_props(built,nobody)
        for mesh: MeshInstance3D in meshes:
            shaded += int(mesh.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
            frames[mesh.get_active_material(0)] = true
        var words := {}
        var fits := true
        var post: Vector2 = Routes.sign_point(stop)
        for label: Label3D in labels:
            words[label.text] = true
            fits = fits and label.get_aabb().size.x<=1.6 and not label.shaded
            var off := Vector2(label.global_position.x,label.global_position.z)-post
            fits = fits and off.length()<0.2 and label.global_position.y>_surface(post)+1.6
        var numbers := " · ".join(Routes.routes_of(id).map(func(n: int) -> String: return str(n)))
        check(words.keys()==["А  %s  ·  %s" % [stop.name.to_upper(),numbers]] and fits,"%s: the board says «%s», on both sides" % [id,words.keys()])
        # `sample` and the drawn ground differ by half a metre at some stops: nothing may hang in the air.
        check(absf(built.position.y-_surface(post))<0.01,"%s: the sign stands on the drawn ground (sample is off by %.2f m)" % [id,height(post)-built.position.y])
        check(labels[0].global_basis.z.dot(labels[1].global_basis.z)<-0.99,"%s: the two texts look apart" % id)
        _paint(id,stop,built)
        if id=="proseka":
            check(words.has("А  ПРОСЕКА  ·  1"),"the text of one route")
        if id=="opushka":
            check(words.has("А  ОПУШКА  ·  1 · 2"),"the text of a shared stop")
    check(shaded==0,"a stop has no shadows on a phone")
    # Eight colours, the furniture and the paint.
    check(frames.size()<=Routes.PALETTE.size()+2,"materials are shared by all stops (%d)" % frames.size())

func _surface(at: Vector2) -> float:
    var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x,60.0,at.y),Vector3(at.x,-60.0,at.y))
    return course.get_world_3d().direct_space_state.intersect_ray(ray).position.y

func _paint(id: String, stop: Dictionary, built: Node3D) -> void:
    var paint: MeshInstance3D = built.get_node("Paint")
    var nose := Vector2(-sin(stop.yaw),-cos(stop.yaw))
    var low := INF
    var high := -INF
    var ok := true
    var points: Array[Vector3] = []
    points.assign(paint.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
    for i in points.size()-2: # an edge runs from a corner to the second next: look at its middle too
        points.append((points[i]+points[i+2])*0.5)
    for vertex in points:
        var p := paint.global_transform*vertex
        var at := Vector2(p.x,p.z)
        low = minf(low,(at-stop.park).dot(nose))
        high = maxf(high,(at-stop.park).dot(nose))
        var across: float = (at-stop.park).dot(Routes.side(stop))
        ok = ok and across>LANE_EDGE and across<2.2 and absf(p.y-_surface(at)-0.05)<0.03
    check(ok and absf(high-low-5.0)<0.02 and absf(high+low)<0.02,"%s: the paint is 5 m along the lane and lies on the ground" % id)
