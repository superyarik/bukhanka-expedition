extends SceneTree

var failures := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, label: String) -> void:
    print(("PASS " if yes else "FAIL ")+label)
    failures += int(not yes)

func bounds(n: Node3D) -> AABB:
    var box := AABB()
    for part in n.find_children("*","MeshInstance3D",true,false):
        var mesh := part as MeshInstance3D
        var piece: AABB = (n.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
        box = piece if not box.has_surface() else box.merge(piece)
    return box

func _probe() -> void:
    var art: Script = load("res://eight_by_eight_art.gd")
    check(art!=null,"dedicated 8×8 art module")
    if art==null:
        quit(1)
        return
    var van: Node3D = art.body(0)
    var cab: Node3D = art.body(1)
    var tyre: Node3D = art.wheel()
    for part: Node3D in [van,cab,tyre]:
        root.add_child(part)
    check(van.find_child("VanShell",true,false)!=null,"8×8 van full shell")
    check(cab.find_child("CabShell",true,false)!=null and cab.find_child("FlatbedDeck",true,false)!=null,"Golovastik cab and open load platform")
    check(cab.find_child("RearCabWindows",true,false)!=null,"Golovastik two rear cab window recesses")
    check(van.find_child("FrontArmor",true,false)!=null and cab.find_child("FrontArmor",true,false)!=null,"both models have the reference-style armored bumper")
    check(van.find_child("RearTowHook",true,false)!=null and cab.find_child("RearTowHook",true,false)!=null,"rear hitch on both bodies")
    var tire := bounds(tyre)
    check(absf(tire.size.x-.63)<.05 and absf(tire.size.y-.98)<.045 and absf(tire.size.z-.98)<.045 and tire.get_center().length()<.02,"wide symmetric tires fit chassis axes and radius")
    for shell: Node3D in [van,cab]:
        var a := bounds(shell)
        var mesh_pieces := shell.find_children("*","MeshInstance3D",true,false)
        check(a.end.y>1.91 and a.end.y<2.10 and a.position.z<-2.18 and a.end.z>2.05 and a.size.x<2.46,"body height, wheelbase-compatible envelope and -Z front match art contract")
        check(mesh_pieces.size()<=16 and not mesh_pieces.is_empty(),"mesh pieces consolidated for mobile rendering")
    quit(int(failures!=0))
