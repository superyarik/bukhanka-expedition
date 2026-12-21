extends SceneTree
const FreeMap = preload("res://free_map.gd")
const RouteMap = preload("res://route_map.gd")
var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    failures += int(not ok)

func _probe() -> void:
    for size_and_full in [[Vector2(161,110),false],[Vector2(509,312),true]]:
        var m := FreeMap.new()
        m.size=size_and_full[0]
        m.setup(Rect2(-720,-415,1440,1400),[],[],PackedVector3Array(),size_and_full[1])
        root.add_child(m)
        var at := Vector3(30,0,-12)
        var p := Vector2(at.x,at.z)
        var base := m._at(p)
        for direction: Vector3 in [Vector3.BACK,Vector3.FORWARD,Vector3.LEFT,Vector3.RIGHT,Vector3(.32,0,-.8)]:
            m.track(at,direction)
            var vr := direction.cross(Vector3.UP)
            var projected_right := m._at(p+Vector2(vr.x,vr.z))-base
            var projected_fwd := m._at(p+Vector2(direction.x,direction.z))-base
            check(projected_fwd.cross(projected_right)>0.0,"%s: world passenger side maps right of forward %s" % [m.large,direction])
            check(m.heading.dot(projected_fwd.normalized())>.9999,"%s: arrow follows the map-projected road direction %s" % [m.large,direction])
        check(m._at(p+Vector2(0,5)).y<base.y,"usual starting direction remains up")
    var trial := RouteMap.new()
    root.add_child(trial)
    check(trial.project(Vector3(-5,0,50)).x>trial.project(Vector3(0,0,50)).x,"timed-course passenger side maps right when driving up")
    print("MAP failures=",failures)
    quit(int(failures!=0))
