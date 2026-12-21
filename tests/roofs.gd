extends SceneTree

class CapturedTerrain extends "res://expedition_terrain.gd":
    var roof_instances: Array[Transform3D] = []
    var mesh_data: Array
    func _flush() -> void:
        mesh_data = _prop["roof"].surface_get_arrays(0)
        for key in _entries:
            if _entries[key][0] != "roof":
                continue
            for instance in _entries[key][1]:
                roof_instances.append(instance[0])
        super._flush()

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
    var town := Rect2(-423.0,-147.0,90.0,110.0)
    var samples := 0
    var closed_outward := 0
    var visible_from_above := 0
    var embedded_eaves := 0
    var physical := 0
    var garage_open := false
    var space := course.get_world_3d().direct_space_state
    var local_inside := Vector3(0,.27,0)
    var v: PackedVector3Array = course.mesh_data[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = course.mesh_data[Mesh.ARRAY_NORMAL]
    for xf in course.roof_instances:
        var o := xf.origin
        if not town.has_point(Vector2(o.x,o.z)):
            continue
        samples += 1
        var outward := 0
        var tops := 0
        for j in range(0,v.size(),3):
            var mid := (v[j]+v[j+1]+v[j+2])/3.0
            # Godot uses clockwise front faces: reverse the usual CCW cross product.
            var nrm := (v[j+2]-v[j]).cross(v[j+1]-v[j]).normalized()
            if nrm.dot(mid-local_inside) > .05 and normals[j].dot(nrm) > .99:
                outward += 1
                if nrm.y > .40:
                    tops += 1
        if outward == 8: closed_outward += 1
        if tops == 4: visible_from_above += 1
        var height: float = o.y-course.sample(o.x,o.z)
        var roof_wall_y: float = course.sample(o.x,o.z)+.20+3.25+roundf((height-3.45)/.82)*.82
        var wall_fraction: float = (xf.basis.x.length()-.72)/xf.basis.x.length()
        var eave_y: float = o.y + xf.basis.y.length()*(1.0-wall_fraction)
        if eave_y < roof_wall_y-.004 and eave_y > roof_wall_y-.115:
            embedded_eaves += 1
        for local_x: float in [-.29,.29]:
            var pt := xf * Vector3(local_x,1.0-2.0*absf(local_x),.08)
            var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pt + Vector3.UP*2.0,pt-Vector3.UP*.13,1))
            if hit.has("position") and absf(hit.position.y-pt.y)<.037 and hit.normal.y<.999 and hit.normal.y>.65:
                physical += 1
    var gar := Vector3(-369,course.sample(-369,-108),-108)
    var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(gar+Vector3.UP*6.,gar+Vector3.UP*2.65,1))
    var inside := space.intersect_ray(PhysicsRayQueryParameters3D.create(gar+Vector3(0,1.4,-5.6),gar+Vector3(0,1.4,1.2),1))
    garage_open = inside.is_empty()
    check(samples == 13,"13 settlement gables are present")
    check(closed_outward == samples and visible_from_above == samples,"gable slopes, ends and soffit use outward winding and normals")
    check(embedded_eaves == samples,"roof sits into wall across the full width without a coplanar base or a gap")
    check(physical == 2*samples,"roof collision agrees with both visual slopes on every house")
    check(garage_open and down.has("position") and absf(down.position.y-(gar.y+3.51))<.035,"flat garage roof collides without blocking its open doorway")
    print("ROOFS failures=",failures)
    quit(0 if failures==0 else 1)
