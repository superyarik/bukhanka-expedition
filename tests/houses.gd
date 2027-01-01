extends SceneTree
## Doors, windows and plinths of every house of the world, without the game: the real terrain builds them, the test
## reads the batched boxes. A house is a wall box with a gable roof over it; its openings are the flat boxes on its
## walls, its foot is the plinth and the step under them. The cardboard houses have nodes of their own.
## What touches the ground at one point touches it along its whole outline, and everything else hangs together with it:
## the houses, the garages, the station, the mill and its wheel, the towers, the log piles, every post of the world,
## the reeds at the stone ford. No stone lies before a door.
const Cardboard = preload("res://cardboard_town.gd")
const Destinations = preload("res://exploration_destinations.gd")
const AIR := 0.10 # m between two openings, and from an opening to the edge of its wall
const HOUSES := 22 # 13 in the settlement, 2 at the station, 7 log cabins
const MILL := Vector2(6,235) # one corner stands over its stream: there the plinth ends on the water
const STEP := 0.25 # m between two points of a foot that are measured
const HANG := 0.02 # m that a foot may end over the ground at any of them
const WAY := 1.2 # m before a door step, and 0.4 m more to each side than it is wide, are free of stones
const ROADSIDE := 1.0 # m from a house with its plinth and step to the edge of a road

class CapturedTerrain extends "res://expedition_terrain.gd":
    var parts := {} # kind -> [transform, size]
    func _flush() -> void:
        for batch: Array in _entries.values():
            for item: Array in batch[1]:
                var xf: Transform3D = item[0]
                parts.get_or_add(batch[0],[]).append([xf.orthonormalized(),xf.basis.get_scale()])
        super._flush()

var failures := 0
var scenery: Array[RID] = []
var feet := {} # building -> the most air under its foot, and where
var loose := PackedStringArray() # parts that hang together with nothing on the ground

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func _probe() -> void:
    var course := CapturedTerrain.new()
    root.add_child(course)
    current_scene = course
    await physics_frame
    await physics_frame
    var space := course.get_world_3d().direct_space_state
    for body: CollisionObject3D in get_nodes_in_group("SceneryCollision"): scenery.append(body.get_rid())
    var found := 0
    var doors := 0
    var near := [INF,""] # the least air between two openings
    var tight := {} # every wall that has less than AIR
    var edge := [INF,""] # and to the edge of the wall
    var askew := PackedStringArray()
    var blind := PackedStringArray()
    var water: float = (course.find_child("ShallowFord",true,false) as MeshInstance3D).get_aabb().position.y
    var blocked := PackedStringArray() # stones before a door step
    var soft := PackedStringArray() # steps that a vehicle drives through
    var sunk := [INF,""] # how far the lower edge of a door or a window, or the top of a step, is over the ground, the least
    var flush := [INF,""] # how far a door stands before the plinth or the wall behind it, the least
    var buried := PackedStringArray() # signs in a wall
    var boards: Array[Node] = course.find_children("*","Label3D",true,false)
    var roads: Array[PackedVector2Array] = course.map_paths() # the same lines as in _road_distance and route_distance
    var verge := [INF,""] # the least way from a house to the middle of a road
    for wall: Array in course.parts.box:
        var size: Vector3 = wall[1]
        var at: Transform3D = wall[0]
        if size.x<3.5 or size.y<2.2 or size.z<3.0 or not _roofed(at,course.parts.roof): continue
        found += 1
        var own_doors := 0
        var plinth := size.z*0.5
        var foot: Array[Rect2] = [Rect2(-size.x*0.5,-size.z*0.5,size.x,size.z)]
        for board: Label3D in boards:
            for share: float in [-0.5,0.0,0.5]:
                var inside: Vector3 = (at.affine_inverse()*(board.global_transform*Vector3(board.get_aabb().size.x*share,0,0))).abs()
                if inside.x<size.x*0.5 and inside.y<size.y*0.5 and inside.z<size.z*0.5 and not board.text in buried: buried.append(board.text)
        for part: Array in course.parts.box:
            var box: Vector3 = part[1]
            var local: Vector3 = at.affine_inverse()*part[0].origin
            if absf(local.x)>0.01 or absf(local.z)>size.z*0.5+0.6 or box.z<0.5 or local.y-box.y*0.5>-size.y*0.5-0.05: continue
            foot.append(Rect2(local.x-box.x*0.5,local.z-box.z*0.5,box.x,box.z))
            if absf(local.z)<0.01: plinth = box.z*0.5
            else:
                var point := PhysicsPointQueryParameters3D.new()
                point.position = part[0].origin+Vector3.UP*(box.y*0.5-0.05)
                for p in _outline(part+["box"]): _least(sunk,_over(course,p+Vector3.UP*box.y),at)
                if space.intersect_point(point).is_empty(): soft.append("%.0f %.0f" % [at.origin.x,at.origin.z])
                var way_in := Rect2(local.x-box.x*0.5-0.4,local.z-box.z*0.5-WAY,box.x+0.8,WAY)
                for stone: Array in course.parts.stone:
                    var lies: Vector3 = at.affine_inverse()*stone[0].origin
                    var round := maxf(stone[1].x,stone[1].z)*0.5
                    if absf(lies.y)<3.0 and way_in.grow(round).has_point(Vector2(lies.x,lies.z)): blocked.append("%.1f %.1f at the house %.0f %.0f" % [stone[0].origin.x,stone[0].origin.z,at.origin.x,at.origin.z])
        var mill := Vector2(at.origin.x,at.origin.z).distance_to(MILL)<1.0
        _stand(course,"house %.0f %.0f" % [at.origin.x,at.origin.z],at,Vector2(size.x*0.5+0.5,size.z*0.5+(2.6 if mill else 0.7)),water if mill else -INF)
        var middle := Vector2(at.origin.x,at.origin.z)
        var way := _to_road(roads,middle,at.basis.get_euler().y,foot)
        if way<verge[0]: verge = [way,"%.0f %.0f" % [middle.x,middle.y]]
        for side: float in [-1.0,1.0]:
            var openings: Array[Rect2] = [] # seen from the front, y upwards from the middle of the wall
            for part: Array in course.parts.box:
                var box: Vector3 = part[1]
                # Frames and doors. Panes are thinner, logs and plinths wider, steps lower.
                if box.z<0.08 or box.z>0.2 or box.x<0.7 or box.x>1.5 or box.y<0.7 or box.y>2.2: continue
                if part[0].origin.distance_squared_to(at.origin)>100.0: continue
                var local: Transform3D = at.affine_inverse()*part[0]
                if absf(local.origin.z-side*size.z*0.5)>0.25 or not local.basis.is_equal_approx(Basis.IDENTITY): continue
                for p in _outline(part+["box"]): _least(sunk,_over(course,p),at)
                if box.y>1.5:
                    var before: float = absf(local.origin.z)+box.z*0.5-plinth
                    if before<flush[0]: flush = [before,"%.0f %.0f" % [at.origin.x,at.origin.z]]
                openings.append(Rect2(local.origin.x-box.x*0.5,local.origin.y-box.y*0.5,box.x,box.y))
            var here := "%.0f %.0f %s" % [at.origin.x,at.origin.z,"front" if side<0.0 else "back"]
            var low := INF
            for opening in openings: low = minf(low,opening.get_center().y)
            for i in openings.size():
                var a := openings[i]
                own_doors += int(a.size.y>1.5)
                var border := minf(size.x*0.5-maxf(-a.position.x,a.end.x),size.y*0.5-a.end.y)
                if border<edge[0]: edge = [border,here]
                for j in range(i+1,openings.size()):
                    var b := openings[j]
                    var air := maxf(maxf(a.position.x,b.position.x)-minf(a.end.x,b.end.x),maxf(a.position.y,b.position.y)-minf(a.end.y,b.end.y))
                    if air<near[0]: near = [air,here]
                    if air<AIR: tight[here] = true
                # A window of the upper row stands over something of the lower one.
                if a.get_center().y>low+1.2 and not openings.any(func(b: Rect2) -> bool:
                        return b.get_center().y<a.get_center().y-1.0 and absf(b.get_center().x-a.get_center().x)<0.01):
                    askew.append(here)
            if side<0.0 and openings.size()<3: blind.append(here)
        doors += own_doors
        if own_doors!=1: blind.append("%.0f %.0f has %d doors" % [at.origin.x,at.origin.z,own_doors])
    check(found==HOUSES and doors==HOUSES and blind.is_empty(),"every house has one door and windows beside it (%d houses, %d doors; %s)" % [found,doors,blind])
    check(tight.is_empty(),"doors and windows stand %.2f m apart or more: %.3f at %s; closer on %d walls %s" % [AIR,near[0],near[1],tight.size(),tight.keys()])
    check(edge[0]>=AIR,"they keep %.2f m to the edge of the wall: %.3f at %s" % [AIR,edge[0],edge[1]])
    check(askew.is_empty(),"the upper windows stand in line with the lower row: %s" % [askew])
    for place: Array in [["garage of the settlement",-366.95,-108,8.0,6.8],["garage of the station",286.05,627,8.0,6.8],["platform",247,632,27.5,2.0],["wagons",239.2,637,26.0,1.6],
            ["square",-354,-74,12.6,8.2],["crates",263,616,9.0,0.8],["crates at the garage",303,628,9.0,0.8],["tower on the path",course.center_x(378.0)+9.4,378,1.7,1.7],["tower on the hill",428,307,1.7,1.7],
            ["tower at the quarry",-401,501,1.7,1.7],["fence at the quarry",-401,496,11.5,0.3],["log pile at the cordon",course.center_x(0.0)-8.0,6,0.6,0.1],["log pile at the mill",course.center_x(254.0)+8.0,254,0.6,0.1],
            ["log pile 1 at the store",125,572,0.6,0.1],["log pile 2 at the store",127,576,0.6,0.1],["log pile 3 at the store",130,575,0.6,0.1]]:
        _stand(course,place[0],Transform3D(Basis.IDENTITY,Vector3(place[1],course.sample(place[1],place[2]),place[2])),Vector2(place[3],place[4]),-INF)
    buried = _posts(course,boards,buried)
    _cardboard_feet(course)
    _reeds(course)
    _ford_stones(course)
    var hangs := feet.keys().filter(func(name: String) -> bool: return feet[name][0]>HANG)
    hangs.sort_custom(func(a: String,b: String) -> bool: return feet[a][0]>feet[b][0])
    check(feet.size()==HOUSES+16+13+2 and hangs.is_empty(),"every foot goes down to the drawn ground along its whole outline (%d buildings); over it: %s" % [feet.size(),hangs.map(func(name: String) -> String: return "%s %.2f m at %.1f %.1f" % [name,feet[name][0],feet[name][1].x,feet[name][1].z])])
    check(loose.is_empty(),"no part of a building hangs in the air: %d do, %s" % [loose.size(),loose.slice(0,12)])
    check(sunk[0]>-0.05,"no door, window or step is sunk in the ground: %.3f m over it at %s" % sunk)
    check(blocked.is_empty(),"no stone lies before a door step: %s" % [blocked])
    check(soft.is_empty(),"every step stops a vehicle; not at: %s" % [soft])
    check(flush[0]>=0.02,"the doors stand before the plinth, so that they do not flicker: %.3f m at %s" % flush)
    check(boards.size()>50 and buried.is_empty(),"no sign is inside a wall or behind its post (%d signs; %s)" % [boards.size(),buried])
    var clear: float = course.HALF_WIDTH+ROADSIDE
    check(verge[0]>=clear,"no house stands on a road, %.2f m from its middle or more: %.2f at %s" % [clear,verge[0],verge[1]])
    _cardboard(course.get_node("CardboardTown/Buildings"))
    quit(int(failures>0))

## The lower edge of a part, a point every STEP metres: round a box, under a log that lies.
func _outline(part: Array) -> PackedVector3Array:
    var at: Transform3D = part[0]
    var size: Vector3 = part[1]
    var out := PackedVector3Array()
    if part[2]=="trunk":
        for i in ceili(size.y/STEP)+1:
            var t := float(i)/ceili(size.y/STEP)
            out.append(at*Vector3(0,(t-0.5)*size.y,0)+Vector3.DOWN*lerpf(0.5,0.38,t)*size.x)
        return out
    for edge in 4:
        var along := Vector3.RIGHT if edge<2 else Vector3.BACK
        var corner := Vector3(0,-0.5,0)+(Vector3.BACK if edge<2 else Vector3.RIGHT)*(float(edge%2)-0.5)
        var steps := maxi(1,ceili((size*along).length()/STEP))
        for i in steps+1: out.append(at*((corner+along*(float(i)/steps-0.5))*size))
    return out

## The ground as it is drawn: its triangles are wide, sample() is a formula. Its collision has the same triangles.
func _over(course: Node3D, p: Vector3, water := -INF) -> float:
    var ray := PhysicsRayQueryParameters3D.create(p+Vector3.UP*9.0,p+Vector3.DOWN*9.0,1,scenery)
    var hit := course.get_world_3d().direct_space_state.intersect_ray(ray)
    return p.y-maxf(hit.position.y if hit else p.y-9.0,water)

func _stands_up(part: Array) -> bool:
    return part[2]=="box" and part[0].basis.y.y>0.99

func _least(best: Array, value: float, at: Transform3D) -> void:
    if value<best[0]:
        best[0] = value
        best[1] = "%.0f %.0f" % [at.origin.x,at.origin.z]

func _is_post(part: Array) -> bool:
    var size: Vector3 = part[1]
    # Not the ribs of a wagon, not reeds; what is over a rail is a wheel and stands on that, see tests/steam_engine.gd.
    var at: Vector3 = part[0].origin
    var on_rail: bool = at.x>160.0 and at.x<330.0 and absf(absf(at.z-Destinations.TRACK_Z)-Destinations.RAIL_Z)<0.05
    return _stands_up(part) and size.y>=0.5 and maxf(size.x,size.z)<=0.35 and minf(size.x,size.z)>=0.06 and not on_rail

## Everything in a rectangle round `at`: what touches the ground does so along its whole outline, apart from where
## another part is under it, and the rest touches what stands.
func _stand(course: CapturedTerrain, name: String, at: Transform3D, half: Vector2, water: float) -> void:
    var own := []
    var turn := at.affine_inverse()
    for kind: String in ["box","roof","trunk","cylinder"]:
        for item: Array in course.parts[kind]:
            var middle: Vector3 = turn*item[0].origin
            if absf(middle.x)>half.x or absf(middle.z)>half.y or absf(middle.y)>12.0: continue
            var low := Vector3(0.5,0.0 if kind=="roof" else 0.5,0.5)
            var box: AABB = (turn*item[0])*AABB(-low*item[1],item[1])
            if kind=="trunk" and absf(item[0].basis.y.y)>0.9: continue # a tree
            own.append([item[0],item[1],kind,box])
    var air := -INF
    var place := at.origin
    var held := [] # touches the ground, or something that is held
    for part: Array in own:
        if not (_stands_up(part) or part[2]=="trunk"): continue
        var worst := -INF
        var least := INF
        var where := Vector3.ZERO
        for p in _outline(part):
            var over := _over(course,p,water)
            least = minf(least,over)
            var local := turn*p
            if over>worst and not own.any(func(o: Array) -> bool:
                    return not is_same(o,part) and _stands_up(o) and o[3].position.y<local.y-0.01 and AABB(o[3].position,Vector3(o[3].size.x,1.0,o[3].size.z)).grow(0.01).has_point(Vector3(local.x,o[3].position.y,local.z))):
                worst = over
                where = p
        if least>(0.6 if _is_post(part) else HANG): continue
        held.append(part)
        if worst>air:
            air = worst
            place = where
    feet[name] = [air,place]
    var i := 0
    while i<held.size():
        for part: Array in own:
            if not held.any(func(o: Array) -> bool: return is_same(o,part)) and part[3].grow(0.0005).intersects(held[i][3]): held.append(part)
        i += 1
    for part: Array in own:
        if not held.any(func(o: Array) -> bool: return is_same(o,part)): loose.append("%s: %s %.2v at %.1v" % [name,part[2],part[1],part[0].origin])

## The posts of signs, lamps, gates, towers and fences, wherever they are.
func _posts(course: CapturedTerrain, boards: Array[Node], buried: PackedStringArray) -> PackedStringArray:
    var count := 0
    var air := -INF
    var place := Vector3.ZERO
    for item: Array in course.parts.box:
        var post := [item[0],item[1],"box"]
        if not _is_post(post): continue
        count += 1
        for board: Label3D in boards:
            if board.position.distance_squared_to(post[0].origin)>16.0: continue
            for i in 21:
                var inside: Vector3 = (post[0].affine_inverse()*(board.global_transform*Vector3(board.get_aabb().size.x*(i/20.0-0.5),0,0))).abs()
                if inside.x<post[1].x*0.5 and inside.y<post[1].y*0.5 and inside.z<post[1].z*0.5 and not board.text in buried: buried.append(board.text)
        for p in _outline(post):
            var over := _over(course,p)
            if over>air:
                air = over
                place = p
    feet["%d posts" % count] = [air,place]
    return buried

func _reeds(course: CapturedTerrain) -> void:
    var count := 0
    var air := -INF
    var place := Vector3.ZERO
    for item: Array in course.parts.box:
        if item[1].x>0.05 or item[1].z>0.05 or item[1].y<0.5: continue
        count += 1
        for p in _outline(item+["box"]):
            var over := _over(course,p)
            if over>air:
                air = over
                place = p
    feet["%d reeds" % count] = [air,place]

## The stones on the banks of the stone ford. The ground there is drawn in rows 5 m apart.
func _ford_stones(course: CapturedTerrain) -> void:
    var count := 0
    var apart := 0.0
    var highest := [-INF,Vector3.ZERO]
    var tall := 0.0
    for item: Array in course.parts.stone:
        var p: Vector3 = item[0].origin
        if absf(p.x-468.0)>70.0 or absf(p.z-65.0)>20.0: continue
        count += 1
        var foot: Vector3 = p-Vector3.UP*item[1].y*0.5
        var over := _over(course,foot)
        if over>highest[0]: highest = [over,p]
        tall = maxf(tall,over+item[1].y)
        apart = maxf(apart,absf(foot.y-over-course.drawn_east(p.x,p.z)))
    check(count>60 and highest[0]<-0.03 and apart<0.01,"the %d stones at the stone ford lie in the drawn ground, %.2f m of them at least (%.0f, %.0f); drawn_east knows it to %.3f m" % [count,-highest[0],highest[1].x,highest[1].z,apart])
    check(tall<0.55,"and stand no higher than %.2f m over it: nothing stops a vehicle there" % tall)

func _cardboard_feet(course: Node3D) -> void:
    for building: Node in course.get_node("CardboardTown/Buildings").get_children():
        var air := -INF
        var place := Vector3.ZERO
        for panel: Node3D in building.get_node("Panels").get_children():
            var box: Node3D = panel.get_child(0)
            if panel.position.y-box.scale.y*0.5>0.01: continue
            for p in _outline([panel.global_transform,box.scale,"box"]):
                var over := _over(course,p)
                if over>air:
                    air = over
                    place = p
        feet["cardboard "+building.name] = [air,place]

## The same for the two fronts of each cardboard house. And an awning, with its strips, hangs over the windows and
## the door and under the sign, not across them.
func _cardboard(town: Node3D) -> void:
    var fronts := 0
    var awnings := 0
    var near := [INF,""]
    var across := PackedStringArray()
    for building: Node in town.get_children():
        var panels := building.get_node("Panels").get_children()
        for front: Node3D in panels.filter(func(panel: Node3D) -> bool: return panel.get_children().any(_is_frame)):
            fronts += 1
            var board: MeshInstance3D = front.get_child(0)
            var frames: Array[Rect2] = []
            var sign_low := INF
            for child: Node in front.get_children():
                if child is Label3D: sign_low = child.position.y-0.285 # half of the plate behind it
                elif _is_frame(child): frames.append(_rect(child))
            for i in frames.size():
                var a := frames[i]
                var air := minf(board.scale.x*0.5-maxf(-a.position.x,a.end.x),sign_low-a.end.y)
                for j in range(i+1,frames.size()):
                    var b := frames[j]
                    air = minf(air,maxf(maxf(a.position.x,b.position.x)-minf(a.end.x,b.end.x),maxf(a.position.y,b.position.y)-minf(a.end.y,b.end.y)))
                if air<near[0]: near = [air,building.name]
            if frames.size()!=3: across.append("%s has %d frames" % [building.name,frames.size()])
            for awning: Node3D in panels:
                if awning.rotation.x==0.0 or front.position.z<0.0: continue
                awnings += 1
                var turn := front.transform.affine_inverse()*awning.transform
                var under: float = (turn*(Vector3(0,-0.5,-0.5)*(awning.get_child(0) as Node3D).scale)).y # its edge at the wall
                var over := -INF
                for part: Node3D in awning.get_children(): over = maxf(over,(turn*(part.position+Vector3(0,0.5,-0.5)*part.scale)).y)
                if over>sign_low or frames.any(func(frame: Rect2) -> bool: return frame.end.y>under):
                    across.append("%s: awning %.2f..%.2f, sign from %.2f" % [building.name,under,over,sign_low])
    check(fronts==24 and near[0]>=AIR,"doors, windows and signs of the cardboard houses stand %.2f m apart or more (%d fronts): %.3f at %s" % [AIR,fronts,near[0],near[1]])
    check(awnings==3 and across.is_empty(),"no awning of the cardboard town cuts a window, a door or a sign (%d awnings; %s)" % [awnings,across])

func _is_frame(node: Node) -> bool:
    var box := node as MeshInstance3D
    return box!=null and box.scale.y>0.3 and box.scale.x>0.3 and (box.material_override as StandardMaterial3D).albedo_color==Cardboard.INK

func _rect(box: Node3D) -> Rect2:
    return Rect2(box.position.x-box.scale.x*0.5,box.position.y-box.scale.y*0.5,box.scale.x,box.scale.y)

## How near the middle of a road comes to the rectangles of a house that stands in `middle`, turned by `yaw`.
func _to_road(roads: Array[PackedVector2Array], middle: Vector2, yaw: float, foot: Array[Rect2]) -> float:
    var least := INF
    for road in roads:
        for i in road.size()-1:
            if Geometry2D.get_closest_point_to_segment(middle,road[i],road[i+1]).distance_to(middle)>30.0: continue
            var steps := ceili(road[i].distance_to(road[i+1])/0.25)
            for k in steps+1:
                var local := (road[i].lerp(road[i+1],float(k)/steps)-middle).rotated(yaw)
                for rect in foot: least = minf(least,((local-rect.get_center()).abs()-rect.size*0.5).max(Vector2.ZERO).length())
    return least

func _roofed(at: Transform3D, roofs: Array) -> bool:
    return roofs.any(func(roof: Array) -> bool:
        return Vector2(roof[0].origin.x-at.origin.x,roof[0].origin.z-at.origin.z).length()<0.01 and roof[0].origin.y>at.origin.y)
