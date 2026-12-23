extends SceneTree

# The pile as it was before it could have fewer boxes, measured on 2026-12-23.
const FULL_VERTICES := 1296
const FULL_BOX := AABB(Vector3(-0.95295,1.115,0.518877),Vector3(1.905901,0.938195,1.209253))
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
    _gifts(van,cab)
    _fewer_gifts(art,cab)
    quit(int(failures!=0))

func _gifts(van: Node3D, cab: Node3D) -> void:
    check(van.find_child("NewYearGifts",true,false)==null,"van has no gifts")
    var gifts := cab.find_child("NewYearGifts",true,false) as MeshInstance3D
    check(gifts!=null,"Golovastik flatbed carries NewYearGifts")
    if gifts==null:
        return
    var sizes: Array = gifts.get_meta("box_sizes",[])
    check(sizes.size()>=7 and sizes.size()<=9,"7-9 gift boxes (%d)" % sizes.size())
    var meshes := [gifts]
    meshes.append_array(gifts.find_children("*","MeshInstance3D",true,false))
    check(meshes.size()<=5 and gifts.mesh.get_surface_count()<=5,"gift pile is at most 5 draw calls (%d meshes, %d surfaces)" % [meshes.size(),gifts.mesh.get_surface_count()])
    check(gifts.find_children("*","CollisionObject3D",true,false).is_empty(),"gifts have no collision")
    var deck_node := cab.find_child("FlatbedDeck",true,false) as MeshInstance3D
    var deck: AABB = (cab.global_transform.affine_inverse() * deck_node.global_transform) * deck_node.get_aabb()
    var inner: AABB = (cab.global_transform.affine_inverse() * gifts.global_transform) * gifts.get_aabb()
    for s: Vector3 in sizes:
        check(s.x>=0.249 and s.y>=0.249 and s.z>=0.249 and maxf(s.x,maxf(s.y,s.z))<=0.601,"gift box size in 0.25-0.6 m")
    check(gifts.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"gift pile casts shadows")
    check(inner.position.x>=deck.position.x-0.001 and inner.end.x<=deck.end.x+0.001 and inner.position.z>=deck.position.z-0.001 and inner.end.z<=deck.end.z+0.001,"gifts inside deck on X/Z")
    check(inner.position.y>=deck.end.y-0.02,"gifts not below deck top")

func boxes(gifts: Node3D) -> int:
    return gifts.get_meta("box_sizes").size()

func _fewer_gifts(art: Script, cab: Node3D) -> void:
    if not "GIFT_COUNT" in art.get_script_constant_map():
        check(false,"the pile can have fewer boxes")
        return
    var full: MeshInstance3D = art.gifts()
    var vertices := 0
    for i in full.mesh.get_surface_count():
        vertices += full.mesh.surface_get_array_len(i)
    var box := full.get_aabb()
    check(full.mesh.get_surface_count()==5 and vertices==FULL_VERTICES and boxes(full)==9 and art.GIFT_COUNT==9,"the full pile has 5 surfaces, %d vertices and 9 boxes" % vertices)
    check(box.position.distance_to(FULL_BOX.position)<0.002 and box.size.distance_to(FULL_BOX.size)<0.002,"and its old place (%s)" % box)
    for count: int in [6,3]:
        var part: MeshInstance3D = art.gifts(count)
        check(boxes(part)==count and part.get_meta("box_sizes")==full.get_meta("box_sizes").slice(0,count) and absf(part.get_aabb().position.y-box.position.y)<0.001,"%d boxes: the first ones of the pile, on the deck" % count)
        part.free()
    var ground: MeshInstance3D = art.gifts(3,0.0)
    # The ribbon is 4 mm wider than the box on every side.
    check(boxes(ground)==3 and absf(ground.get_aabb().position.y+0.004)<0.001,"three boxes stand at height 0 (%.3f)" % ground.get_aabb().position.y)
    var pile := cab.find_child("NewYearGifts",true,false) as MeshInstance3D
    for count: int in [6,3,0]:
        art.set_gift_count(cab,count)
        check(boxes(pile)==count and pile.visible==(count>0),"%d boxes left on the flatbed" % count)
    art.set_gift_count(cab,9)
    check(pile.visible and boxes(pile)==9 and pile.get_aabb().is_equal_approx(box) and cab.find_children("NewYearGifts*","MeshInstance3D",true,false).size()==1,"all nine are back, in the same node")
    full.free()
    ground.free()
