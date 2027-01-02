extends SceneTree
## The big rock over the mountain hangar and its road: heights, faces, colliders and budget. The drives are in
## tests/summit_drive.gd. tests/fixtures/summit_land.json holds the land before there was a rock: sums of the
## heights of every 4 m in blocks of 40 m, and the state of the random numbers after the trees were planted. After a
## wanted change of the land or of the trees run the test with `-- --write-land`; near the rock bake it anew before.
const Terrain = preload("res://expedition_terrain.gd")
const L = preload("res://summit_layout.gd")
const Hangar = preload("res://mountain_hangar_layout.gd")
const LAND := "res://tests/fixtures/summit_land.json"
const MOST_FACES := 12000
const MOST_DRAWS := 10         # the rock, its signs, the two boards with letters and the far body
const MOST_FAR := 999          # triangles of the coarse body behind the view distance

var course: Terrain
var space: PhysicsDirectSpaceState3D
var no_land: Array[RID] = []
var errors := 0
var rng := RandomNumberGenerator.new()

func _initialize() -> void:
    _run.call_deferred()

func check(yes: bool,label: String) -> void:
    print("PASS " if yes else "FAIL ",label)
    errors += int(not yes)

func _run() -> void:
    rng.seed = 48
    probe_land()
    course = Terrain.new()
    root.add_child(course)
    await physics_frame
    await physics_frame
    space = root.world_3d.direct_space_state
    for body: CollisionObject3D in course.find_children("*","CollisionObject3D",true,false):
        if not body.has_meta("expedition_terrain_surface"): no_land.append(body.get_rid())
    var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAND))
    if writes():
        fixture.rng = str(course._rng.state)
        write(fixture)
    check(str(course._rng.state)==fixture.rng,"the trees are drawn in the old random order: %s" % course._rng.state)
    var inside := Array(course.scatter_spots).filter(func(p: Vector2) -> bool: return L.footprint(p) and p.x>462.0 or L.road_gap(p).x<2.5)
    check(inside.is_empty(),"no tree and no stone of the open land stands on the rock or beside its road: %s" % [inside])
    probe_road()
    probe_surface()
    probe_faces()
    probe_bake()
    probe_return()
    probe_buried()
    probe_feet()
    probe_front()
    probe_signs()
    probe_far_body()
    probe_view()
    print("SUMMIT failures=",errors)
    quit(int(errors>0))

func writes() -> bool:
    return "--write-land" in OS.get_cmdline_user_args()

func write(fixture: Dictionary) -> void:
    FileAccess.open(LAND,FileAccess.WRITE).store_string(JSON.stringify(fixture,"",false))

## The rock changes the height of the world on its own site only.
func probe_land() -> void:
    var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAND))
    var columns := int(fixture.columns)
    var moved: Array[Vector2] = []
    var spread := 0
    var low := 0.0
    var high := 0.0
    for block in fixture.sums.size():
        var corner: Vector2 = Vector2(fixture.from[0],fixture.from[1])+Vector2(block%columns,block/columns)*fixture.block
        var sum := 0.0
        for j in 10:
            for i in 10:
                var p := corner+Vector2(i,j)*float(fixture.step)
                var land := Terrain.land(p.x,p.y)
                sum += land
                var now := land
                if L.BOUNDS.grow(8).has_point(p):
                    now = Terrain.sample(p.x,p.y)
                    if not L.footprint(p) and absf(now-land)>0.0001: spread += 1
                    low = minf(low,now-land)
                    high = maxf(high,now-land)
                elif block%7==0: spread += int(Terrain.sample(p.x,p.y)!=land)
        if absf(sum-fixture.sums[block])>0.01: moved.append(corner)
        if writes(): fixture.sums[block] = snappedf(sum,0.001)
    if writes():
        write(fixture)
        print("WRITTEN land, %d blocks moved, at %s" % [moved.size(),moved.slice(0,8)])
        moved.clear()
    check(moved.is_empty(),"the land under and round the rock is the old one: %d of %d blocks moved, at %s" % [moved.size(),fixture.sums.size(),moved.slice(0,8)])
    check(spread==0,"outside of its foot the rock changes no height: %d places" % spread)
    check(low>=0.0 and high>60.0,"the rock stands on the land, up to %.1f m high, nowhere under it (%.2f)" % [high,low])
    var bad := 0
    for i in 400: # the hall, the apron and the lane to it
        var p := Vector2(rng.randf_range(424,504.5),Hangar.MOUTH.y+rng.randf_range(-8.5,8.5))
        if L.road_gap(p).x<1.0: continue
        bad += int(absf(Terrain.sample(p.x,p.y)-Terrain.land(p.x,p.y))>0.0001)
    check(bad==0,"the hall and the way in keep their heights: %d moved" % bad)

func hit(p: Vector2,from := 200.0) -> Dictionary:
    return space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x,from,p.y),Vector3(p.x,-50,p.y),1))

func beside(i: int,off: float) -> Vector2:
    var road := L.ROCK.road
    var way := Vector2(road[mini(i+1,road.size()-1)].x-road[maxi(i-1,0)].x,road[mini(i+1,road.size()-1)].z-road[maxi(i-1,0)].z).normalized()
    return Vector2(road[i].x,road[i].z)+Vector2(-way.y,way.x)*off

func probe_road() -> void:
    var road := L.ROCK.road
    var half := L.ROCK.half
    var last := road.size()-1
    var steepest := 0.0
    var turn_width := 99.0
    var leg_width := 99.0
    var turns := 0
    var turning := false
    var tightest := 99.0
    for i in range(1,road.size()):
        var flat := Vector2(road[i].x-road[i-1].x,road[i].z-road[i-1].z).length()
        steepest = maxf(steepest,absf(road[i].y-road[i-1].y)/flat)
        if i<8 or i>last-8: continue
        var a := Vector2(road[i].x-road[i-6].x,road[i].z-road[i-6].z)
        var b := Vector2(road[i+6].x-road[i].x,road[i+6].z-road[i].z)
        var radius := 6.0/maxf(absf(a.angle_to(b)),0.0001)
        if i>60 and i<last-60: tightest = minf(tightest,radius)
        # Free width between the stones of the edge, or between the edge of the gravel and the rock.
        var free := 2.0*half[i]-1.4
        if radius<14.0 and i>60 and i<last-60:
            turn_width = minf(turn_width,free)
            turns += int(not turning)
            turning = true
        else:
            leg_width = minf(leg_width,free)
            if radius>40.0: turning = false
    check(turns==4,"four hairpins: %d" % turns)
    check(tightest>11.0,"the middle of a hairpin has a radius of %.1f m" % tightest)
    check(leg_width>=8.0 and turn_width>=10.0,"free width between the edge stones: %.1f m, in the hairpins %.1f m" % [leg_width,turn_width])
    check(steepest<=0.125,"grade at most %.1f %%" % (steepest*100.0))
    check(absf(road[0].y-Terrain.land(road[0].x,road[0].z))<0.1 and absf(road[-1].y-L.TOP_Y)<0.02 and Vector2(road[-1].x,road[-1].z).distance_to(L.TOP)<10.0,"from the land to the top: %.2f to %.2f m, %d m long" % [road[0].y,road[-1].y,last])
    # What the wheels feel: the collider under five lines along the road, a point every metre.
    var step := 0.0
    var bend := 0.0
    var tilt := 0.0
    var wrong := 0.0
    var missed: Array[String] = []
    for part: float in [-0.8,-0.4,0.0,0.4,0.8]:
        var before := NAN
        var rise := NAN
        for i in range(-3,road.size()):
            var p := beside(maxi(i,0),half[maxi(i,0)]*part)
            if i<0: p += Vector2(road[0].x-road[1].x,road[0].z-road[1].z).normalized()*-i
            var found := hit(p,160.0)
            if found.is_empty() or (i>=0 and found.collider.is_in_group("SceneryCollision")):
                missed.append("%d/%.1f" % [i,part])
                continue
            var y: float = found.position.y
            if i>=14: wrong = maxf(wrong,absf(y-Terrain.sample(p.x,p.y)))
            if is_finite(before):
                step = maxf(step,absf(y-before))
                if is_finite(rise): bend = maxf(bend,absf(y-before-rise))
                rise = y-before
            before = y
            if i>=14: tilt = maxf(tilt,absf(y-road[i].y)/maxf(absf(part)*half[i],1.0))
    check(missed.is_empty(),"nothing of the rock lies on the road: %s" % [missed.slice(0,8)])
    check(step<0.24 and bend<0.16,"no step in the road: at most %.3f m in a metre, %.3f m between two metres" % [step,bend])
    check(tilt<0.03,"level across: at most %.1f %%" % (tilt*100.0))
    check(wrong<0.02,"the height of the world is the road that is there: %.3f m off" % wrong)

func probe_surface() -> void:
    var worst := 0.0
    var at := Vector2.ZERO
    var low := 0
    var seen := 0
    for i in 6000:
        var p := L.BOUNDS.position+Vector2(rng.randf(),rng.randf())*L.BOUNDS.size
        if not Geometry2D.is_point_in_polygon(p,L.ROCK.outline) or L.HALL.grow(1.5).has_point(p): continue
        var height := Terrain.sample(p.x,p.y)
        if height-Terrain.land(p.x,p.y)<1.0: continue
        seen += 1
        var found := hit(p)
        if found.is_empty() or found.position.y<height-0.05: low += 1
        # Higher only where a block or an edge stone lies on it.
        elif found.position.y-height>maxf(0.05,worst):
            var stone := false
            for t in range(0,L.ROCK.loose_faces.size(),3):
                stone = stone or L.ROCK.loose_faces[t].distance_to(found.position)<9.0 and Geometry3D.segment_intersects_triangle(found.position+Vector3.UP,found.position-Vector3.UP,L.ROCK.loose_faces[t],L.ROCK.loose_faces[t+1],L.ROCK.loose_faces[t+2])!=null
            if not stone:
                worst = found.position.y-height
                at = p
    check(seen>2500 and low==0 and worst==0.0,"the collider is the height of the world: %d places, %d fall through, off by %.2f m at %s" % [seen,low,worst,at])
    var top := INF
    for i in 120:
        var p := L.TOP+Vector2.from_angle(rng.randf()*TAU)*sqrt(rng.randf())*(L.TOP_RADIUS-5.0)
        top = minf(top,hit(p).position.y)
    check(absf(top-L.TOP_Y)<0.25,"the top is level: lowest %.2f" % (top-L.TOP_Y))

func probe_faces() -> void:
    var faces := L.ROCK.faces
    check(L.ROCK.road_corners%3==0 and course.get_node("SummitRoad").is_in_group("Dirt") and course.get_node("SummitRock").is_in_group("SceneryCollision"),"road and rock are bodies of their own")
    var hidden := 0
    var thin := 0
    var edges := {}
    for t in range(0,faces.size(),3):
        var a := faces[t]
        var b := faces[t+1]
        var c := faces[t+2]
        var n := (c-a).cross(b-a).normalized()
        # Only the broken wall over the gate hangs over here and there, and there every face looks out of it.
        var wall := a.x<488.0 and absf(a.z-341.0)<26.0
        hidden += int(n.y<0.0 and (not wall or n.x>-0.05))
        if t>=L.ROCK.road_corners: thin += int(minf((b-a).angle_to(c-a),minf((a-b).angle_to(c-b),(a-c).angle_to(b-c)))<deg_to_rad(9.0))
        for k in 3:
            var u := Vector3i((faces[t+k]*200.0).round())
            var v := Vector3i((faces[t+(k+1)%3]*200.0).round())
            if u==v: continue
            var key := [u,v] if u<v else [v,u]
            edges[key] = edges.get(key,0)+1
    check(hidden==0,"every face looks up or out of the rock: %d do not" % hidden)
    check(thin<40,"no slivers: %d faces with a corner under 9 degrees" % thin)
    # An edge that belongs to one face only is the rim of a hole, or it is out of sight: in the ground or behind the concrete.
    var open: Array[String] = []
    for key: Array in edges:
        if edges[key]!=1: continue
        var mid := (Vector3(key[0])+Vector3(key[1]))*0.0025
        if mid.y<minf(drawn(mid),Terrain.land(mid.x,mid.z)+0.06): continue
        if absf(mid.x-478.24)<0.1 and Vector2((mid.z-341.0)/8.4,maxf(mid.y-Hangar.FLOOR_TOP-1.54,0.0)/6.8).length()<1.0: continue
        open.append("(%.1f, %.1f, %.1f) %.1f m over the land" % [mid.x,mid.y,mid.z,mid.y-Terrain.land(mid.x,mid.z)])
    check(open.is_empty(),"no open seam in the rock: %d %s" % [open.size(),open.slice(0,6)])
    var drawn := 0
    var parts := course.get_node("SummitRoad").find_children("*","MeshInstance3D",false,false)
    for part: MeshInstance3D in parts: drawn += part.mesh.get_faces().size()/3
    var signs: MeshInstance3D = course.get_node("Summit/SummitSigns")
    drawn += signs.mesh.get_faces().size()/3
    drawn += course.get_node("Summit/FarBody").mesh.get_faces().size()/3
    var draws := parts.size()+2+course.get_node("Summit").find_children("*","Label3D",true,false).size()
    # What the ground shaders read: dry gravel, and rock whose walls hold no snow (UV2.x less than 0).
    var odd := 0
    for arrays: Array in L.ROCK.chunks:
        for m: Vector2 in arrays[Mesh.ARRAY_TEX_UV2]: odd += int(m!=Vector2.ZERO and (m.x!=-1.0 or m.y<0.5 or m.y>1.0))
    var shaders := ["res://ground_surface.gdshader","res://ground_surface_full.gdshader"].filter(func(path: String) -> bool: return "UV2.x < 0.0 ? snow_held(upward) : upward" in load(path).code)
    check(odd==0 and shaders.size()==2,"the snow slides off the walls of the rock and stays on the road: %d odd corners, %d of 2 shaders" % [odd,shaders.size()])
    # The shadow comes from small pieces without the road, so that a phone draws only those near the camera into it.
    var cast := 0
    var widest := 0.0
    for shade: MeshInstance3D in course.get_node("Summit").find_children("*","MeshInstance3D",false,false).filter(func(part: MeshInstance3D) -> bool: return part.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY):
        cast += shade.mesh.get_faces().size()/3
        widest = maxf(widest,maxf(shade.get_aabb().size.x,shade.get_aabb().size.z))
    check(cast==(L.ROCK.chunks.reduce(func(sum: int,arrays: Array) -> int: return sum+arrays[Mesh.ARRAY_INDEX].size()/3,0))-L.ROCK.road_corners/3 and widest<150.0 and parts.all(func(part: MeshInstance3D) -> bool: return part.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
        "all of the rock casts a shadow, in pieces of at most %.0f m: %d triangles" % [widest,cast])
    check(drawn<=MOST_FACES and draws<=MOST_DRAWS,"%d triangles in %d draw calls, %d and %d are allowed" % [drawn,draws,MOST_FACES,MOST_DRAWS])

## What one sees, what one bumps into and what the file was made from are the same.
func probe_bake() -> void:
    check(L.ROCK.made_from==load("res://tools/bake_summit.gd").made_from(),"rock.res comes from the present tool, layout and land: if not, run tools/bake_summit.gd")
    var solid := {}
    for list: PackedVector3Array in [L.ROCK.faces,L.ROCK.loose_faces]:
        for t in range(0,list.size(),3): solid[triangle(list[t],list[t+1],list[t+2])] = true
    var seen := {}
    var twice := 0
    var stones: Array[Vector3] = []
    for arrays: Array in L.ROCK.chunks:
        var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
        for t in range(0,index.size(),3):
            var key := triangle(at[index[t]],at[index[t+1]],at[index[t+2]])
            twice += int(seen.has(key))
            seen[key] = true
            if not solid.has(key): stones.append((at[index[t]]+at[index[t+1]]+at[index[t+2]])/3.0)
    var unseen := 0
    for t in range(0,L.ROCK.faces.size(),3): unseen += int(not seen.has(triangle(L.ROCK.faces[t],L.ROCK.faces[t+1],L.ROCK.faces[t+2])))
    # Only the stones of the edge are drawn one by one and held by a wall along all of them.
    var edge := PackedVector2Array()
    for p in L.ROCK.loose_faces: edge.append(Vector2(p.x,p.z))
    var astray := 0
    for p in stones:
        var gap := INF
        for q in edge: gap = minf(gap,q.distance_squared_to(Vector2(p.x,p.z)))
        astray += int(gap>2.3*2.3)
    check(unseen==0 and twice==0 and astray==0 and stones.size()>1000,"every solid face of the rock is drawn, once, and all else that is drawn is a stone of the edge: %d not drawn, %d twice, %d of %d faces elsewhere" % [unseen,twice,astray,stones.size()])
    var built := PackedInt32Array()
    for title: String in ["SummitRoad","SummitRock"]:
        built.append((course.get_node(title).find_children("*","CollisionShape3D",false,false)[0].shape as ConcavePolygonShape3D).get_faces().size())
    check(built[0]==L.ROCK.road_corners and built[0]+built[1]==L.ROCK.faces.size()+L.ROCK.loose_faces.size(),"and the bodies hold all of them: %s corners" % built)

func triangle(a: Vector3,b: Vector3,c: Vector3) -> Array:
    var three := [Vector3i((a*1000.0).round()),Vector3i((b*1000.0).round()),Vector3i((c*1000.0).round())]
    three.sort()
    return three

## Where R may bring a van back to: see lab.gd, last_safe.
func probe_return() -> void:
    var wrong := PackedStringArray()
    var may := func(p: Vector3) -> bool: return L.may_return(p,Terrain.land(p.x,p.z))
    for i in L.ROCK.road.size():
        if not may.call(L.ROCK.road[i]+Vector3.UP*0.5): wrong.append("road %d" % i)
    for k in 12:
        var p := L.TOP+Vector2.from_angle(k)*k
        if not may.call(Vector3(p.x,L.TOP_Y+0.5,p.y)): wrong.append("top %s" % p)
    for x in range(400,504,2):
        for z: float in [338.0,341.0,344.0]:
            if not may.call(Vector3(x,(Hangar.FLOOR_TOP if x>478 else Terrain.sample(x,z))+0.5,z)): wrong.append("the way in %d" % x)
    check(wrong.is_empty(),"R may bring a van back to the whole road, the top, the apron and the hall: not to %s" % wrong)
    wrong.clear()
    var ledges := 0
    for x in range(441,702,3):
        for z in range(237,550,3):
            var p := Vector2(x,z)
            var land := Terrain.land(x,z)
            if L.height(x,z,land,true)==land or L.road_gap(p).x<0.0 or p.distance_to(L.TOP)<L.TOP_RADIUS: continue
            ledges += 1
            if may.call(Vector3(x,L.height(x,z,0.0,true)+0.5,z)): wrong.append(str(p))
    check(wrong.is_empty() and ledges>1000,"and to none of %d other places on the rock: %s" % [ledges,wrong.slice(0,5)])
    var van := RigidBody3D.new()
    van.freeze = true
    root.add_child(van)
    var says := []
    for at: Vector3 in [Vector3(470,54,430),Vector3(8,2,-23)]:
        for pose: Array in [[0.0,Vector3.ZERO,0.0],[0.15,Vector3(0,0.9,0),0.9],[0.5,Vector3.ZERO,0.0],[0.0,Vector3(1.5,0,0),0.0],[0.0,Vector3.ZERO,-5.0]]:
            van.global_transform = Transform3D(Basis(Vector3.RIGHT,pose[0]),at)
            van.angular_velocity = pose[1]
            van.linear_velocity = Vector3(4,pose[2],0)
            says.append(L.calm(van))
    van.free()
    check(says==[true,true,false,false,false,true,true,true,true,true],"a van that leans, rolls or falls is not calm near the rock; elsewhere nobody asks: %s" % [says])

## The ground under the rock has no slope and no colour of its own: none of its faces may come out anywhere.
func probe_buried() -> void:
    var plain := 0
    var out := PackedStringArray()
    for body: Node in course.get_children():
        if not (body is StaticBody3D and body.has_meta("winter_ground")) or body.name=="SummitRoad": continue
        for part: MeshInstance3D in body.find_children("*","MeshInstance3D",false,false):
            if part.get_aabb().end.x<L.BOUNDS.position.x: continue
            var arrays := part.mesh.surface_get_arrays(0)
            var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
            var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
            for p in at: plain += int(p.x>L.BOUNDS.position.x and L.buries(Vector2(p.x,p.z)))
            for t in range(0,index.size(),3):
                var three := [at[index[t]],at[index[t+1]],at[index[t+2]]]
                if not three.any(func(p: Vector3) -> bool: return p.x>L.BOUNDS.position.x and L.buries(Vector2(p.x,p.z))): continue
                for w: Vector3 in [Vector3(1,0,0),Vector3(0,1,0),Vector3(0,0,1),Vector3(.5,.5,0),Vector3(0,.5,.5),Vector3(.5,0,.5),Vector3(.33,.33,.34)]:
                    var p: Vector3 = three[0]*w.x+three[1]*w.y+three[2]*w.z
                    if L.height(p.x,p.z,-99.0)<p.y+0.3: out.append("(%.0f, %.0f)" % [p.x,p.z])
    check(out.is_empty() and plain>1500,"%d corners of the ground lie deep under the rock with all their faces: %s come out" % [plain,out.slice(0,6)])

## The height of the ground as it is drawn: its triangles are wide and lie up to half a metre under land(). Only the land,
## without the rock.
func drawn(p: Vector3) -> float:
    var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x,200,p.z),Vector3(p.x,-50,p.z),1,no_land)
    var found := space.intersect_ray(ray)
    return found.position.y if found else -INF

## Nothing hangs in the air: neither the stones at the foot and at the edge of the road nor the posts of the signs.
func probe_feet() -> void:
    var surface := func(p: Vector3) -> float:
        return Terrain.sample(p.x,p.z) if L.footprint(Vector2(p.x,p.z)) else drawn(p)
    # The blocks come last, ten faces with eight corners each. Before them the line that holds a car at the edge.
    var loose := L.ROCK.loose_faces
    var air := -INF
    var at := Vector3.ZERO
    var blocks := 0
    var t := loose.size()-30
    while t>=0:
        var corners := {}
        for p in loose.slice(t,t+30): corners[p] = true
        t -= 30
        if corners.size()!=8: break
        if Vector2(corners.keys()[0].x,corners.keys()[0].z).distance_to(L.CAIRN)<3.0: continue # they lie on each other
        blocks += 1
        var low := corners.keys()
        low.sort_custom(func(a: Vector3,b: Vector3) -> bool: return a.y<b.y)
        for p: Vector3 in low.slice(0,4):
            if p.y-surface.call(p)>air:
                air = p.y-surface.call(p)
                at = p
    check(blocks>25 and air<0.0,"%d blocks lie on the ground with all their corners: the highest %.2f m over it, at %.1v" % [blocks,air,at])
    var signs: PackedVector3Array = course.get_node("Summit/SummitSigns").mesh.get_faces()
    var edges := {} # upright edges: place -> the height of their ends
    for p in signs:
        var place := Vector2i((Vector2(p.x,p.z)*100.0).round())
        var ends: Vector2 = edges.get(place,Vector2(p.y,p.y))
        edges[place] = Vector2(minf(ends.x,p.y),maxf(ends.y,p.y))
    air = -INF
    var posts := 0
    for place: Vector2i in edges:
        if edges[place].y-edges[place].x<2.0: continue # a board
        posts += 1
        var foot := Vector3(place.x*0.01,edges[place].x,place.y*0.01)
        if foot.y-surface.call(foot)>air:
            air = foot.y-surface.call(foot)
            at = foot
    check(posts>=37*4 and air<-0.05,"%d edges of the posts of the signs go into the ground: the highest %.2f m over it, at %.1v" % [posts,air,at])

## Before the gate and in the hall only the first chunk is drawn: nothing of the others may be in sight from there.
func probe_front() -> void:
    var chunks := L.ROCK.chunks
    var box := L.BEFORE_GATE
    var looks := 0
    var lost: Array[String] = []
    var seen := 0
    for i in 1000:
        var eye := box.position+Vector3(rng.randf(),0,rng.randf())*box.size
        if i%5==0: eye = Vector3(rng.randf_range(478.5,503.0),0,rng.randf_range(334.5,347.5))
        eye.y = rng.randf_range(L.FLOOR+0.8,L.FLOOR+4.5) if i%5==0 else lerpf(Terrain.sample(eye.x,eye.z)+1.0,box.end.y-0.1,rng.randf()*rng.randf())
        if not L.before_gate(eye): continue
        for k in 250:
            var c := rng.randi_range(0,chunks.size()-1) if k%5==0 else rng.randi_range(1,chunks.size()-1)
            var v: PackedVector3Array = chunks[c][Mesh.ARRAY_VERTEX]
            var index: PackedInt32Array = chunks[c][Mesh.ARRAY_INDEX]
            var t := rng.randi_range(0,index.size()/3-1)*3
            var u := rng.randf()
            var w := rng.randf()*(1.0-u)
            var n := (v[index[t+2]]-v[index[t]]).cross(v[index[t+1]]-v[index[t]]).normalized()
            var p := v[index[t]]*(1.0-u-w)+v[index[t+1]]*u+v[index[t+2]]*w+n*0.03
            if n.dot(eye-p)<=0.0: continue
            looks += 1
            if not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye,p,1)).is_empty(): continue
            if c==0: seen += 1
            else: lost.append("%.0v from %.0v" % [p,eye])
    check(looks>20000 and seen>1000 and lost.is_empty(),"from before the gate one sees the first chunk only: %d looks, %d at it, %d at others %s" % [looks,seen,lost.size(),lost.slice(0,5)])
    var first: int = chunks[0][Mesh.ARRAY_INDEX].size()/3
    check(first<3200,"and it is a third of the rock: %d faces" % first)

## What is seen of the rock behind the far plane: one mesh, few faces, no hole in it, the same outline.
func probe_far_body() -> void:
    var body: MeshInstance3D = course.get_node("Summit/FarBody")
    var far := body.mesh.get_faces()
    check(body.mesh.get_surface_count()==1 and far.size()/3<=MOST_FAR and body.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
        "the far body is one draw call of %d triangles without a shadow" % (far.size()/3))
    var reach := 0.0
    for v in far: reach = maxf(reach,v.length())
    var code: String = load("res://summit_far.gdshader").code
    var limit := float(code.get_slice("const float REACH = ",1).get_slice(";",0))
    check(reach<limit,"its shader knows how far it reaches: %.0f of %.0f m" % [reach,limit])
    var box := body.global_transform*body.custom_aabb
    check(box.encloses(AABB(Vector3(-700,0,-700),Vector3(1400,200,1400))),"it is in the picture wherever the camera looks")
    # From all sides: what one sees of the near rock one sees of the far body too, and not much beside it.
    var at := body.global_position
    var seen := 0
    var open: Array[String] = []
    var miss := 0.0
    for side in 16:
        var eye := Vector3(562,0,398)+Vector3(sin(TAU*side/16.0),0,cos(TAU*side/16.0))*300.0
        eye.y = Terrain.land(clampf(eye.x,-600,700),clampf(eye.z,-600,600))+6.0+30.0*(side%3)
        for k in 90:
            var t := rng.randi_range(0,L.ROCK.faces.size()/3-1)*3
            var goal := (L.ROCK.faces[t]+L.ROCK.faces[t+1]+L.ROCK.faces[t+2])/3.0
            if goal.y<Terrain.land(goal.x,goal.z)+4.0: continue
            var hit_near := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye,goal+(goal-eye)*0.02,1))
            if hit_near.is_empty() or hit_near.position.distance_to(goal)>0.5: continue
            seen += 1
            var best := INF
            var way := (goal-eye).normalized()
            for f in range(0,far.size(),3):
                var found: Variant = Geometry3D.ray_intersects_triangle(eye-at,way,far[f],far[f+1],far[f+2])
                if found!=null: best = minf(best,(found as Vector3).distance_to(eye-at))
            if best==INF: # at the very edge of the picture of the rock the coarse one may be a little smaller
                way = (goal-Vector3(0,5,0)-eye).normalized()
                for f in range(0,far.size(),3):
                    if Geometry3D.ray_intersects_triangle(eye-at,way,far[f],far[f+1],far[f+2])!=null: best = eye.distance_to(goal)
            if best==INF: open.append("(%.0f, %.0f, %.0f) from %d" % [goal.x,goal.y,goal.z,side])
            else: miss += absf(best-eye.distance_to(goal))
    check(seen>150 and open.is_empty(),"from 16 sides the far body has no hole: %d of %d places of the rock %s" % [open.size(),seen,open.slice(0,5)])
    check(miss/maxi(seen-open.size(),1)<7.0,"and it stands where the rock stands: %.1f m off along the look" % (miss/maxi(seen-open.size(),1)))

## One sees further the higher one stands on the rock, without a jump, and nowhere else.
func probe_view() -> void:
    for farthest: float in [560.0,300.0]:
        var last := L.VIEW
        var jump := 0.0
        var back := 0.0
        for p in L.ROCK.road:
            var view := L.view_far(p+Vector3.UP*3.4,farthest)
            jump = maxf(jump,absf(view-last))
            back = maxf(back,last-view)
            last = view
        check(is_equal_approx(last,farthest) and back<0.001 and jump<4.0,"on the way up the view grows from %d to %d m, at most %.1f m in a metre" % [L.VIEW,last,jump])
    var far_off := 0
    for z in range(-560,561,20):
        for x in range(-560,700,20):
            if L.BOUNDS.grow(30).has_point(Vector2(x,z)): continue
            far_off += int(not is_equal_approx(L.view_far(Vector3(x,Terrain.land(x,z)+4.0,z),560.0),L.VIEW))
    var gate := L.view_far(Vector3(452,47.5,341),560.0)
    check(far_off==0 and is_equal_approx(gate,L.VIEW),"everywhere else and before the gate it stays at %d m: %d places do not" % [L.VIEW,far_off])

## Before every hairpin a warning for both ways, in it arrows; all of it stands off the gravel and can be read.
func probe_signs() -> void:
    var turns := L.turns()
    var bends := turns.map(func(turn: Dictionary) -> float: return turn.side)
    check(turns.size()==4 and bends==[-1.0,1.0,-1.0,1.0],"the hairpins go left and right in turn: %s" % [bends])
    var faces: PackedVector3Array = course.get_node("Summit/SummitSigns").mesh.get_faces()
    var on_road := 0
    var poles := 0
    for v in faces:
        var gap := L.road_gap(Vector2(v.x,v.z))
        if gap.y<0.0 or v.y>L.ROCK.road[int(gap.y)].y+2.2: continue
        poles += 1
        # The boards stand across the line of the edge stones, which reach 0.7 m onto the road.
        on_road += int(gap.x<-1.0)
    check(poles>200 and on_road==0,"the signs leave the road its width: %d of %d corners are on it" % [on_road,poles])
    for turn: Dictionary in turns:
        for from: Array in [[turn.first-40,1.0],[turn.last+40,-1.0]]: # seen from a driver 27 m before it
            var i: int = from[0]
            if i<0 or i>=L.ROCK.road.size(): continue
            var eye := L.ROCK.road[i]+Vector3.UP*2.0
            var seen := false
            for t in range(0,faces.size(),3):
                var middle := (faces[t]+faces[t+1]+faces[t+2])/3.0
                if (faces[t+2]-faces[t]).cross(faces[t+1]-faces[t]).dot(eye-middle)<=0.0 or middle.distance_to(eye)>36.0: continue
                if L.heading(i).dot(Vector2(middle.x-eye.x,middle.z-eye.z).normalized())*from[1]<0.9: continue
                if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye,middle+(eye-middle).normalized()*0.1,1)).is_empty(): seen = true
            check(seen,"a sign is in sight 27 m before the hairpin at metre %d, on the way %s" % [turn.first,"up" if from[1]>0.0 else "down"])
    for text: Label3D in course.get_node("Summit").find_children("*","Label3D",true,false):
        var at := text.global_transform
        var box := text.get_aabb()
        var eye := at*(box.get_center()+Vector3(0,0,9))
        var free := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye,at.origin+at.basis.z*.1,1)).is_empty()
        var board := 0
        for c: Vector3 in [box.position,box.end,Vector3(box.position.x,box.end.y,0),Vector3(box.end.x,box.position.y,0)]:
            var p := at*Vector3(c.x*.96,c.y*.72,0) # without the room over and under the letters
            for t in range(0,faces.size(),3):
                if Geometry3D.segment_intersects_triangle(p,p-at.basis.z*.3,faces[t],faces[t+1],faces[t+2])!=null:
                    board += 1
                    break
        check(free and board==4,"«%s» lies on its board and can be read from 9 m: %d of 4 corners" % [text.text.replace("\n"," "),board])
