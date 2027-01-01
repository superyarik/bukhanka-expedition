extends SceneTree
## Doors, windows and plinths of every house of the world, without the game: the real terrain builds them, the test
## reads the batched boxes. A house is a wall box with a gable roof over it; its openings are the flat boxes on its
## walls, its foot is the plinth and the step under them. The cardboard houses have nodes of their own.
const AIR := 0.10 # m between two openings, and from an opening to the edge of its wall
const HOUSES := 22 # 13 in the settlement, 2 at the station, 7 log cabins
const MILL := Vector2(6,235) # stands over its stream, not on the ground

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
    for wall: Array in course.parts.box:
        var size: Vector3 = wall[1]
        var at: Transform3D = wall[0]
        if size.x<3.5 or size.y<2.2 or size.z<3.0 or not _roofed(at,course.parts.roof): continue
        found += 1
        var own_doors := 0
        for part: Array in course.parts.box:
            var box: Vector3 = part[1]
            var local: Vector3 = at.affine_inverse()*part[0].origin
            if Vector2(at.origin.x,at.origin.z).distance_to(MILL)<1.0: break
            if absf(local.x)>0.01 or absf(local.z)>size.z*0.5+0.6 or box.z<0.5 or local.y-box.y*0.5>-size.y*0.5-0.05: continue
            for i in 25:
                var low: Vector3 = part[0]*(Vector3(float(i%5)/4.0-0.5,-0.5,floorf(i/5.0)/4.0-0.5)*box)
                var ray := PhysicsRayQueryParameters3D.create(Vector3(low.x,at.origin.y+9.0,low.z),Vector3(low.x,at.origin.y-9.0,low.z),1,walls)
                var air: float = low.y-space.intersect_ray(ray).position.y # the drawn ground, not its formula
                if air>hover[0]: hover = [air,"%.0f %.0f" % [at.origin.x,at.origin.z]]
        for side: float in [-1.0,1.0]:
            var openings: Array[Rect2] = [] # seen from the front, y upwards from the middle of the wall
            for part: Array in course.parts.box:
                var box: Vector3 = part[1]
                # Frames and doors. Panes are thinner, logs and plinths wider, steps lower.
                if box.z<0.08 or box.z>0.2 or box.x<0.7 or box.x>1.5 or box.y<0.7 or box.y>2.2: continue
                if part[0].origin.distance_squared_to(at.origin)>100.0: continue
                var local: Transform3D = at.affine_inverse()*part[0]
                if absf(local.origin.z-side*size.z*0.5)>0.25 or not local.basis.is_equal_approx(Basis.IDENTITY): continue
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
    _cardboard(course.get_node("CardboardTown/Buildings"))
    quit(int(failures>0))

## An awning hangs over the windows and the door and under the sign, not across them.
func _cardboard(town: Node3D) -> void:
    var awnings := 0
    var across := PackedStringArray()
    for building: Node in town.get_children():
        var panels := building.get_node("Panels").get_children()
        var awning: Array = panels.filter(func(panel: Node3D) -> bool: return panel.rotation.x!=0.0)
        if awning.is_empty(): continue
        awnings += 1
        var front: Node3D = panels.filter(func(panel: Node3D) -> bool: return panel.rotation.is_zero_approx() and panel.position.z>0.0)[0]
        var board: MeshInstance3D = awning[0].get_child(0)
        var turn: Transform3D = front.transform.affine_inverse()*awning[0].transform
        var under: float = (turn*(Vector3(0,-0.5,-0.5)*board.scale)).y # its edge at the wall
        var over: float = (turn*(Vector3(0,0.5,-0.5)*board.scale)).y
        for child: Node in front.get_children():
            var box := child as MeshInstance3D
            if box==null or box.scale.x<0.5 or box.scale.y<0.1: continue # labels, tape, bars
            var low := box.position.y-box.scale.y*0.5
            var high := box.position.y+box.scale.y*0.5
            if box.scale.x<front.get_child(0).scale.x*0.9 and high>under and low<over:
                across.append("%s %.2f..%.2f" % [building.name,low,high])
    check(awnings==3 and across.is_empty(),"no awning of the cardboard town cuts a window, a door or a sign (%d awnings; %s)" % [awnings,across])

func _roofed(at: Transform3D, roofs: Array) -> bool:
    return roofs.any(func(roof: Array) -> bool:
        return Vector2(roof[0].origin.x-at.origin.x,roof[0].origin.z-at.origin.z).length()<0.01 and roof[0].origin.y>at.origin.y)
