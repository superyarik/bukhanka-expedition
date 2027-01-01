extends SceneTree
## The two fords: the drawn water and the height a wheel finds stay where they were in 0.42.0.
const Terrain = preload("res://expedition_terrain.gd")
const SINK := 0.022 # a contact is wet when it lies more than this under the water
# What is drawn and what a wheel is told differ at the pond by half of its disc.
const MILL_Y := -0.305
const STONE_Y := 2.844
const STONE_LEVEL := 2.85
const POND_Y := -0.735
var failures := 0
var course: Node3D

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func _run() -> void:
    course = Terrain.new()
    root.add_child(course)
    await process_frame
    surface_and_contact_unchanged()
    course.free()
    print("FAILURES ",failures)
    quit(mini(failures,1))

func mill() -> MeshInstance3D:
    return course.get_node("ShallowFord")

func stone() -> MeshInstance3D:
    for part: MeshInstance3D in course.get_node("Destinations").find_children("*","MeshInstance3D",false,false):
        if is_equal_approx(part.mesh.get_aabb().size.x,144.0):
            return part
    return null

## The cross sections in the numbers of 0.42.0, [x, z of one bank, z of the other]: written out here,
## so that the test does not follow a change of the layout.
func mill_sections() -> Array:
    return range(79).map(func(i: int) -> Array:
        var x := -78.0+i*2.0
        var axis := 239.0+1.65*sin((x+5.0)*0.073)+0.027*(x+5.0)
        return [x,axis-3.4,axis+3.4])

func stone_sections() -> Array:
    return range(37).map(func(i: int) -> Array:
        var x := 395.0+i*4.0
        var axis := 65.0+2.1*sin((x-468.0)*0.041)
        var half := 7.3*lerpf(0.25,1.0,smoothstep(0.0,17.0,72.0-absf(x-468.0)))
        return [x,axis-half,axis+half])

func surface_and_contact_unchanged() -> void:
    # The water, its sections, where it is drawn, and under which height a contact is wet.
    for ford: Array in [["mill",mill(),mill_sections(),MILL_Y,MILL_Y],["stone",stone(),stone_sections(),STONE_Y,STONE_LEVEL]]:
        var label: String = "surface_and_contact_unchanged: the %s ford" % ford[0]
        var node: MeshInstance3D = ford[1]
        if node==null:
            check(false,label+" is not there")
            continue
        var sections: Array = ford[2]
        var faces := node.mesh.get_faces()
        check(node.global_transform==Transform3D.IDENTITY and faces.size()==(sections.size()-1)*6,"%s has %d triangles in place" % [label,faces.size()/3])
        var banks := PackedVector3Array()
        for section: Array in sections:
            banks.append_array([Vector3(section[0],ford[3],section[1]),Vector3(section[0],ford[3],section[2])])
        var used := {}
        var stray := 0
        for p in faces:
            var near := -1
            for i in banks.size():
                if banks[i].distance_to(p)<0.001: near = i
            stray += int(near<0)
            used[near] = true
        check(stray==0 and used.size()==banks.size(),"%s: its vertices are the %d points of the banks (%d stray)" % [label,banks.size(),stray])
        var wrong := PackedStringArray()
        var points := 0
        # On the joints, beside them and between them, from bank to bank.
        for i in sections.size()-1:
            for share: float in [0.0,0.01,0.5,0.99]:
                var x := lerpf(sections[i][0],sections[i+1][0],share)
                var lo := lerpf(sections[i][1],sections[i+1][1],share)
                var hi := lerpf(sections[i][2],sections[i+1][2],share)
                for place: Array in [[lo-0.03,false],[lo+0.03,true],[lerpf(lo,hi,0.25),true],[(lo+hi)*0.5,true],[lerpf(lo,hi,0.75),true],[hi-0.03,true],[hi+0.03,false]]:
                    points += 1
                    var z: float = place[0]
                    var at := "(%.2f, %.2f)" % [x,z]
                    var drawn := drawn_y(faces,i*6,x,z)
                    if is_finite(drawn)!=place[1] or (place[1] and absf(drawn-ford[3])>0.001): wrong.append("drawn "+at)
                    # A wheel deep under water, just wet, just dry and lifted over it.
                    for wheel: Array in [[-0.6,true],[-SINK-0.002,true],[-SINK+0.002,false],[0.0,false],[0.4,false]]:
                        var found: float = course.water_y_at_contact(Vector3(x,ford[4]+wheel[0],z))
                        var want: bool = place[1] and wheel[1]
                        if is_finite(found)!=want or (want and absf(found-ford[3])>0.001): wrong.append("contact %+.3f at %s" % [wheel[0],at])
        check(points>800 and wrong.is_empty(),"%s: the drawn height and the contacts at %d points %s" % [label,points,", ".join(wrong.slice(0,4))])
        check(not is_finite(course.water_y_at_contact(Vector3(sections[0][0]-0.05,ford[4]-0.5,(sections[0][1]+sections[0][2])*0.5)))
            and not is_finite(course.water_y_at_contact(Vector3(sections[-1][0]+0.05,ford[4]-0.5,(sections[-1][1]+sections[-1][2])*0.5))),label+" ends where it ended")
    var pond: Array[Node] = course.find_children("*","MeshInstance3D",false,false).filter(func(part: MeshInstance3D) -> bool: return part.mesh is CylinderMesh)
    check(pond.size()==1 and pond[0].position==Vector3(-126,-0.75,-339) and pond[0].scale==Vector3(58,1,37)
        and pond[0].material_override is StandardMaterial3D and pond[0].material_override.albedo_color==Color("#668d8e"),"the pond lies as it lay, in its own material")
    for wheel: Array in [[-0.6,true],[-SINK-0.002,true],[-SINK+0.002,false],[0.4,false]]:
        check(is_finite(course.water_y_at_contact(Vector3(-126.0+57.0,POND_Y+wheel[0],-339)))==wheel[1],"the pond: a contact at %+.3f is %s" % [wheel[0],"wet" if wheel[1] else "dry"])
    check(not is_finite(course.water_y_at_contact(Vector3(-126.0+57.8,POND_Y-0.5,-339))),"the pond ends at its edge")

## The height of the triangles over (x, z), looked for from the vertex `first` on through one segment.
func drawn_y(faces: PackedVector3Array,first: int,x: float,z: float) -> float:
    for t in range(first,first+6,3):
        var a := faces[t]
        var ab := faces[t+1]-a
        var ac := faces[t+2]-a
        var area := ab.x*ac.z-ab.z*ac.x
        var u := ((x-a.x)*ac.z-(z-a.z)*ac.x)/area
        var v := (ab.x*(z-a.z)-ab.z*(x-a.x))/area
        if u>=-0.0001 and v>=-0.0001 and u+v<=1.0001:
            return a.y+ab.y*u+ac.y*v
    return -INF
