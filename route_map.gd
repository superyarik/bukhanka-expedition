extends Control
var line := PackedVector2Array()
var gates := PackedVector2Array()
var marker := Vector2.ZERO
var done := 0
var finish_z := 380.0

func setup(course: Node3D, sections: Array) -> void:
    finish_z = sections[-1]["check_z"]
    for i in range(101):
        var z := finish_z * i / 100.0
        line.append(project(course.point_at(z)))
    for section: Dictionary in sections:
        gates.append(project(course.point_at(section["check_z"])))
    queue_redraw()

func project(p: Vector3) -> Vector2:
    return Vector2(clampf(39.0 - p.x * 0.79, 10.0, 68.0), 122.0 - clampf(p.z / finish_z,0.0,1.0)*108.0)

func track(p: Vector3, cleared: int) -> void:
    marker = project(p)
    done = cleared
    queue_redraw()

func _draw() -> void:
    if line.size() < 2:
        return
    draw_polyline(line,Color("#263b38"),8,true)
    draw_polyline(line,Color("#a3ae98"),3,true)
    for i in gates.size():
        draw_circle(gates[i],3.7,Color("#9bc98c") if i < done else Color("#ecbd71"))
    draw_circle(marker,5.1,Color("#132320"))
    draw_circle(marker,3.8,Color("#f5eee0"))
