extends SceneTree
const Taxi = preload("res://shark_taxi.gd")
const TREE_PARTS := 50 # trunks and crowns of the 25 trees that stand within 34 m of a stop

class CapturedTerrain extends "res://expedition_terrain.gd":
    var nearby: Array[Dictionary] = []
    var tree_parts := 0 # of `nearby`: the trees are not in `_entries`, the forest keeps them
    func _flush() -> void:
        for batch: Array in _entries.values():
            for item: Array in batch[1]:
                keep(batch[0],item[0]*(_prop[batch[0]] as Mesh).get_aabb(),item[0].origin)
        var others := nearby.size()
        for part: Array in _forest.outline_boxes():
            keep(part[0],part[1],part[2])
        tree_parts = nearby.size()-others
        super._flush()
    func keep(kind: String, bounds: AABB, at: Vector3) -> void:
        var center := Vector2(at.x,at.z)
        for stop: Dictionary in Taxi.STOPS:
            if center.distance_squared_to(stop.park) < 34.0*34.0:
                nearby.append({"bounds":bounds,"kind":kind,"at":center})
                return

var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    failures += int(not ok)

func _probe() -> void:
    var course := CapturedTerrain.new()
    root.add_child(course)
    current_scene = course
    await physics_frame
    await physics_frame
    # A new form of a tree changes this count: take the new one only with the trees still in the check.
    check(course.tree_parts==TREE_PARTS,"the trees around the stops are in the check (%d parts of %d)" % [course.tree_parts,TREE_PARTS])
    var space := course.get_world_3d().direct_space_state
    var box := BoxShape3D.new()
    for stop: Dictionary in Taxi.STOPS:
        var basis := Basis(Vector3.UP,stop.yaw)
        var park: Vector2 = stop.park
        var center := Vector3(park.x,0,park.y)
        var physical: Array[String] = []
        var visible: Array[String] = []
        var max_step := 0.0
        # Vehicle envelope sweeps through the bay, then the passenger envelope
        # crosses the curb. Sample at terrain-relative heights, not a floating plane.
        var samples: Array[Vector3] = []
        for tick in range(-20,21):
            samples.append(Vector3(0,0,tick*.5))
        for tick in range(3,floori(float(stop.curb)*2.0)-1):
            samples.append(Vector3(tick*.5,1,0))
        var previous_lane := INF
        for local in samples:
            var p := center+basis*Vector3(local.x,0,local.z)
            p.y=course.sample(p.x,p.z)
            var walking := local.y > 0
            if not walking:
                if is_finite(previous_lane):
                    max_step=maxf(max_step,absf(previous_lane-p.y))
                previous_lane=p.y
            box.size=Vector3(.82,.85,.85) if walking else Vector3(3.0,1.88,4.87)
            var q := PhysicsShapeQueryParameters3D.new()
            q.shape=box
            q.transform=Transform3D(basis,p+Vector3.UP*(.53 if walking else 1.14))
            for hit: Dictionary in space.intersect_shape(q,24):
                if hit.collider.is_in_group("SceneryCollision"):
                    var where: Vector3=hit.collider.global_position
                    var id := "%.1f,%.1f" % [where.x,where.z]
                    if not physical.has(id): physical.append(id)
            var aabb: AABB = q.transform*AABB(-box.size*.5,box.size)
            for prop: Dictionary in course.nearby:
                if aabb.intersects(prop.bounds):
                    var id := "%s@%s" % [prop.kind,prop.at]
                    if not visible.has(id): visible.append(id)
        print(stop.name," physics=",physical," visual=",visible," grade-step=",max_step)
        check(physical.is_empty(),"%s: van and passenger volumes clear of colliders" % stop.name)
        check(visible.is_empty(),"%s: no decorative objects across lane or walk to door" % stop.name)
        check(max_step < .19,"%s: approach is below 38%% grade across samples" % stop.name)
    print("TAXI_ACCESS failures=",failures)
    quit(int(failures!=0))
