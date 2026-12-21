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
        var mesh_pieces := shell.find_children("*","MeshInstance3D",true,false).filter(func(n: Node) -> bool: return not _in_gifts(n))
        check(a.end.y>1.91 and a.end.y<2.10 and a.position.z<-2.18 and a.end.z>2.05 and a.size.x<2.46,"body height, wheelbase-compatible envelope and -Z front match art contract")
        check(mesh_pieces.size()<=16 and not mesh_pieces.is_empty(),"mesh pieces consolidated for mobile rendering")
    _gifts(van,cab)
    quit(int(failures!=0))

func _in_gifts(n: Node) -> bool:
    var p := n
    while p!=null:
        if p.name=="NewYearGifts":
            return true
        p = p.get_parent()
    return false

func _gifts(van: Node3D, cab: Node3D) -> void:
    check(van.find_child("NewYearGifts",true,false)==null,"van has no gifts")
    var gifts := cab.find_child("NewYearGifts",true,false) as Node3D
    check(gifts!=null,"Golovastik flatbed carries NewYearGifts")
    if gifts==null:
        return
    var boxes := gifts.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("Gift"))
    check(boxes.size()>=7 and boxes.size()<=9,"7-9 gift boxes (%d)" % boxes.size())
    check(gifts.find_children("*","CollisionObject3D",true,false).is_empty(),"gifts have no collision")
    var deck_node := cab.find_child("FlatbedDeck",true,false) as Node3D
    var deck: AABB = (cab.global_transform.affine_inverse() * deck_node.global_transform) * (deck_node as MeshInstance3D).get_aabb()
    var inner := AABB()
    var ok_shadow := true
    for part in gifts.find_children("*","MeshInstance3D",true,false):
        var m := part as MeshInstance3D
        ok_shadow = ok_shadow and m.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    for box: Node3D in boxes:
        var a := bounds(box)
        var local := cab.global_transform.affine_inverse() * box.global_transform
        var b: AABB = local * a
        inner = b if not inner.has_surface() else inner.merge(b)
        var s: Vector3 = (box.get_child(0) as MeshInstance3D).mesh.get_aabb().size
        check(s.x>=0.249 and s.y>=0.249 and s.z>=0.249 and maxf(s.x,maxf(s.y,s.z))<=0.601,"gift box size in 0.25-0.6 m")
    check(ok_shadow,"gift meshes cast shadows")
    check(inner.position.x>=deck.position.x-0.001 and inner.end.x<=deck.end.x+0.001 and inner.position.z>=deck.position.z-0.001 and inner.end.z<=deck.end.z+0.001,"gifts inside deck on X/Z")
    check(inner.position.y>=deck.end.y-0.02,"gifts not below deck top")

