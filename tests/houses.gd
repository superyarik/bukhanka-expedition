extends SceneTree
## Doors, windows and plinths of every house of the world, without the game: the real terrain builds them, the test
## reads the batched boxes. A house is a wall box with a gable roof over it; its openings are the flat boxes on its
## walls, its foot is the plinth and the step under them. The cardboard houses have nodes of their own.
const Cardboard = preload("res://cardboard_town.gd")
const AIR := 0.10 # m between two openings, and from an opening to the edge of its wall
const HOUSES := 22 # 13 in the settlement, 2 at the station, 7 log cabins
const MILL := Vector2(6,235) # stands over its stream, not on the ground
const ROADSIDE := 1.0 # m from a house with its plinth and step to the edge of a road
## A road line runs through these two, known and left where they are: the house of the forest cordon and one in the
## outer row of the settlement.
const ON_A_LINE := [Vector2(-11,1),Vector2(-400,-45)]

class CapturedTerrain extends "res://expedition_terrain.gd":
    var parts := {} # kind -> [transform, size]
    func _flush() -> void:
        for batch: Array in _entries.values():
            for item: Array in batch[1]:
                var xf: Transform3D = item[0]
                parts.get_or_add(batch[0],[]).append([xf.orthonormalized(),xf.basis.get_scale()])
        super._flush()

var failures := 0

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
    var walls: Array[RID] = []
    for body: CollisionObject3D in get_nodes_in_group("SceneryCollision"): walls.append(body.get_rid())
    var found := 0
    var doors := 0
    var near := [INF,""] # the least air between two openings
    var tight := {} # every wall that has less than AIR
    var edge := [INF,""] # and to the edge of the wall
    var askew := PackedStringArray()
    var blind := PackedStringArray()
    var hover := [-INF,""] # the most air between a foot and the ground
    var soft := PackedStringArray() # steps that a vehicle drives through
    var flush := [INF,""] # how far a door stands before the plinth or the wall behind it, the least
    var buried := PackedStringArray() # signs in a wall
    var boards: Array[Node] = course.find_children("*","Label3D",true,false)
    var roads: Array[PackedVector2Array] = course.map_paths() # the same lines as in _road_distance and route_distance
    var verge := [INF,""] # the least way from a house to the middle of a road
    var known := PackedStringArray()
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
                if space.intersect_point(point).is_empty(): soft.append("%.0f %.0f" % [at.origin.x,at.origin.z])
            if Vector2(at.origin.x,at.origin.z).distance_to(MILL)<1.0: continue
            for i in 25:
                var low: Vector3 = part[0]*(Vector3(float(i%5)/4.0-0.5,-0.5,floorf(i/5.0)/4.0-0.5)*box)
                var ray := PhysicsRayQueryParameters3D.create(Vector3(low.x,at.origin.y+9.0,low.z),Vector3(low.x,at.origin.y-9.0,low.z),1,walls)
                var air: float = low.y-space.intersect_ray(ray).position.y # the drawn ground, not its formula
                if air>hover[0]: hover = [air,"%.0f %.0f" % [at.origin.x,at.origin.z]]
        var middle := Vector2(at.origin.x,at.origin.z)
        var way := _to_road(roads,middle,at.basis.get_euler().y,foot)
        if ON_A_LINE.any(func(one: Vector2) -> bool: return one.distance_to(middle)<1.0): known.append("%.0f %.0f: %.1f m" % [middle.x,middle.y,way])
        elif way<verge[0]: verge = [way,"%.0f %.0f" % [middle.x,middle.y]]
        for side: float in [-1.0,1.0]:
            var openings: Array[Rect2] = [] # seen from the front, y upwards from the middle of the wall
            for part: Array in course.parts.box:
                var box: Vector3 = part[1]
                # Frames and doors. Panes are thinner, logs and plinths wider, steps lower.
                if box.z<0.08 or box.z>0.2 or box.x<0.7 or box.x>1.5 or box.y<0.7 or box.y>2.2: continue
                if part[0].origin.distance_squared_to(at.origin)>100.0: continue
                var local: Transform3D = at.affine_inverse()*part[0]
                if absf(local.origin.z-side*size.z*0.5)>0.25 or not local.basis.is_equal_approx(Basis.IDENTITY): continue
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
    check(hover[0]<0.0,"every plinth and step goes down into the ground: %.2f m over it at %s" % hover)
    check(soft.is_empty(),"every step stops a vehicle; not at: %s" % [soft])
    check(flush[0]>=0.02,"the doors stand before the plinth, so that they do not flicker: %.3f m at %s" % flush)
    check(boards.size()>50 and buried.is_empty(),"no sign is inside a wall (%d signs; %s)" % [boards.size(),buried])
    var clear: float = course.HALF_WIDTH+ROADSIDE
    check(verge[0]>=clear,"no house stands on a road, %.2f m from its middle or more: %.2f at %s (known: %s)" % [clear,verge[0],verge[1],known])
    _cardboard(course.get_node("CardboardTown/Buildings"))
    quit(int(failures>0))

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
