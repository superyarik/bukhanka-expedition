extends SceneTree
## The baked shade of the van's body and side door (art/tools/bake_van_shade.py): which surfaces carry vertex
## colours, how dark they are, and that the van in the game shows them or, on a phone profile and with
## --gfx-disable=van_shade, none. A parked van with a plain model of its own has none to show.
## Run plain, with -- --mobile-quality and with -- --gfx-disable=van_shade. Run with --fixed-fps 120.
const Variants = preload("res://van_variants.gd")
const BODY = preload("res://art/van_body.glb")
const DOOR = preload("res://art/van_door.glb")
const MobileQuality = preload("res://mobile_quality.gd")
const WashLayout = preload("res://mud_wash_layout.gd")
const PAINTED := ["olive"]
const SHADED := ["olive","bumper","underside","steel"] # of the body; the door has the paint only
const BUMPER_TOP := 0.33
const ON_THE_VAN := 5 # shaded surfaces of body and door
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func _colours(mesh: Mesh, surface: int) -> PackedColorArray:
    var colours: Variant = mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]
    return PackedColorArray() if colours==null else colours

func _mesh(model: PackedScene) -> Mesh:
    var root_node := model.instantiate()
    var mesh: Mesh = (root_node.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D).mesh
    root_node.free()
    return mesh

func _model(label: String, mesh: Mesh, surfaces: int, shaded: Array) -> void:
    check(mesh.get_surface_count()==surfaces,"%s: it keeps its %d surfaces: %d" % [label,surfaces,mesh.get_surface_count()])
    var wrong := []
    var darkest := 1.0
    var lightest := 0.0
    var tinted := 0
    var upper := 1.0
    for i in mesh.get_surface_count():
        var surface: String = mesh.surface_get_material(i).resource_name
        var colours := _colours(mesh,i)
        if surface=="cabin": # its colours are its paint
            continue
        if (surface in shaded)==colours.is_empty():
            wrong.append(surface)
        var points: PackedVector3Array = mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
        for v in colours.size():
            darkest = minf(darkest,colours[v].r)
            lightest = maxf(lightest,colours[v].r)
            tinted += int(maxf(absf(colours[v].r-colours[v].g),absf(colours[v].r-colours[v].b))>0.001)
            if points[v].y>0.8:
                upper = minf(upper,colours[v].r)
    check(wrong.is_empty(),"%s: structure is shaded; glass and lamps are not: %s" % [label,wrong])
    # The renderer takes them as it takes a paint: shares of its screen value. Never black, never brighter than the paint.
    check(darkest>=0.34 and darkest<0.55 and lightest<=1.0 and tinted==0,"%s: a grey shade from %.2f to %.2f" % [label,darkest,lightest])
    # Above the arches a shade on the large panels reads as dirt.
    check(upper>0.95,"%s: nothing is shaded above the sills: %.2f" % [label,upper])
    var walls := _darkest_of_the_walls(mesh)
    check(walls[0]>0.9 and walls[1]>50,"%s: no dark patch on the large panels of the sides: %.2f on %d triangles, at %.2v" % [label,walls[0],walls[1],walls[2]])
    # Two panels meet with a gap of 2 mm: dark walls in it would show as dashes on the clean paint.
    var cracks := _darkest_of_the_cracks(mesh)
    check(cracks[0]>0.9,"%s: no dark walls in the cracks between two panels: %.2f on %d corners, at %.2v" % [label,cracks[0],cracks[1],cracks[2]])

## What belongs to the body alone.
func _ends_and_sides(mesh: Mesh) -> void:
    # On the doors, the rear corners and the nose a few dark vertices smear over big triangles.
    var ends := _darkest_of_the_ends(mesh)
    check(ends[0]>0.98 and ends[1]>0,"painted panels that face back or front are clean: %.2f on %d triangles" % [ends[0],ends[1]])
    var sides := _darkest_of_the_sides(mesh)
    check(sides<0.6,"arches and sills keep their shade: %.2f" % sides)
    var arches := _lightest_of_the_arches(mesh)
    check(arches[0]<0.6 and arches[1]>=8,"the inner walls of the arches are dark at the top: %.2f on %d corners" % arches)

## The darkest corner of painted panels that look at each other across less than 4 mm, how many they are and where it is.
func _darkest_of_the_cracks(mesh: Mesh) -> Array:
    var darkest := 1.0
    var count := 0
    var at := Vector3.ZERO
    for i in mesh.get_surface_count():
        var colours := _colours(mesh,i)
        if colours.is_empty() or not mesh.surface_get_material(i).resource_name in PAINTED:
            continue
        var points: PackedVector3Array = mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
        var normals: PackedVector3Array = mesh.surface_get_arrays(i)[Mesh.ARRAY_NORMAL]
        var near := {}
        for v in points.size():
            var cell := Vector3i((points[v]/0.004).round())
            near[cell] = near.get(cell,[])+[v]
        for v in points.size():
            for n in 27:
                for other: int in near.get(Vector3i((points[v]/0.004).round())+Vector3i(n%3-1,floori(n/3.0)%3-1,floori(n/9.0)-1),[]):
                    var way := points[other]-points[v]
                    if normals[v].dot(normals[other])<-0.9 and way.dot(normals[v])>0.0005 and way.length()<0.004:
                        count += 1
                        if colours[v].r<darkest:
                            darkest = colours[v].r
                            at = points[v]
    return [darkest,count,at]

## The lightest corner at the top of the inner walls of the arches, and how many corners there are.
func _lightest_of_the_arches(mesh: Mesh) -> Array:
    var lightest := 0.0
    var count := 0
    for i in mesh.get_surface_count():
        var colours := _colours(mesh,i)
        if colours.is_empty() or mesh.surface_get_material(i).resource_name!="underside":
            continue
        var points: PackedVector3Array = mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
        var normals: PackedVector3Array = mesh.surface_get_arrays(i)[Mesh.ARRAY_NORMAL]
        for v in points.size():
            if absf(normals[v].x)>0.7 and points[v].y>0.35 and absf(absf(points[v].z)-1.15)<0.45:
                count += 1
                lightest = maxf(lightest,colours[v].r)
    return [lightest,count]

## The darkest corner of the large painted triangles that look to the side, over the bumpers, how many they are and
## where it is. A hinge or a lamp beside them must not smear a shade over them.
func _darkest_of_the_walls(mesh: Mesh) -> Array:
    var darkest := 1.0
    var count := 0
    var at := Vector3.ZERO
    for i in mesh.get_surface_count():
        var colours := _colours(mesh,i)
        if colours.is_empty() or not mesh.surface_get_material(i).resource_name in PAINTED:
            continue
        var arrays := mesh.surface_get_arrays(i)
        var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
        for k in range(0,index.size(),3):
            var a := points[index[k]]
            var b := points[index[k+1]]
            var c := points[index[k+2]]
            var face := (b-a).cross(c-a).normalized()
            if absf(face.x)<0.7 or absf(a.x+b.x+c.x)/3.0<0.89 or minf(a.y,minf(b.y,c.y))<BUMPER_TOP or (b-a).cross(c-a).length()/2.0<0.002:
                continue
            count += 1
            for n in 3:
                if colours[index[k+n]].r<darkest:
                    darkest = colours[index[k+n]].r
                    at = points[index[k+n]]
    return [darkest,count,at]

## The darkest corner of the painted triangles at the rear and the nose that look along the van,
## and how many there are. The arches end at 1.6 m from the middle.
func _darkest_of_the_ends(mesh: Mesh) -> Array:
    var darkest := 1.0
    var count := 0
    for i in mesh.get_surface_count():
        if not mesh.surface_get_material(i).resource_name in PAINTED:
            continue
        var arrays := mesh.surface_get_arrays(i)
        var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
        var colours := _colours(mesh,i)
        if colours.is_empty():
            return [0.0,0] # nothing is baked
        for k in range(0,index.size(),3):
            var a := points[index[k]]
            var b := points[index[k+1]]
            var c := points[index[k+2]]
            var face := (b-a).cross(c-a).normalized()
            if absf(face.z)<0.5 or absf(a.z+b.z+c.z)/3.0<1.7:
                continue
            count += 1
            for n in 3:
                darkest = minf(darkest,colours[index[k+n]].r)
    return [darkest,count]

## The darkest paint between the ends.
func _darkest_of_the_sides(mesh: Mesh) -> float:
    var darkest := 1.0
    for i in mesh.get_surface_count():
        if not mesh.surface_get_material(i).resource_name in PAINTED:
            continue
        var points: PackedVector3Array = mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
        var colours := _colours(mesh,i)
        for v in colours.size():
            if absf(points[v].z)<1.6:
                darkest = minf(darkest,colours[v].r)
    return darkest

## What the player sees of each body surface's paint.
func _paint(body: Node3D) -> Array:
    var seen := []
    for part: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
        if not part.mesh is ArrayMesh:
            continue
        for i in part.mesh.get_surface_count():
            var material := part.get_active_material(i) as StandardMaterial3D
            if material!=null and material.resource_name in SHADED:
                seen.append([material.resource_name,material.vertex_color_use_as_albedo,material.albedo_color,
                    material.next_pass==null,_colours(part.mesh,i)])
    return seen

## A dirty van that went through the wash looks exactly as before the mud.
func _washed(game: Node3D) -> void:
    var clean := _paint(game.body_art)
    game.grime.set_grime(1.0)
    check(_paint(game.body_art)!=clean,"the mud coat is on")
    var x := WashLayout.PARK.get_center().x
    var z := WashLayout.PARK.get_center().y
    game._teleport(Vector3(x,game.course.sample(x,z)+0.63,z),PI)
    var wash: Node3D = game.local_wash
    var done: int = wash.completed
    Input.action_press("Brakes")
    for i in 1200:
        await physics_frame
        if wash.completed>done:
            break
    Input.action_release("Brakes")
    check(wash.completed==done+1 and game.grime.level==0.0,"the wash ran its cycle")
    check(_paint(game.body_art)==clean,"a washed van has the shade of a clean one, on %d surfaces" % clean.size())

## Body surfaces under `root` whose material does not do what is asked, and how many have colours.
func _surfaces(root_node: Node, shown: bool) -> Array:
    var wrong := []
    var count := 0
    for part: MeshInstance3D in root_node.find_children("*","MeshInstance3D",true,false):
        if not part.mesh is ArrayMesh:
            continue
        for i in part.mesh.get_surface_count():
            var material := part.get_active_material(i) as StandardMaterial3D
            if material==null or not material.resource_name in SHADED or _colours(part.mesh,i).is_empty():
                continue
            count += 1
            if material.vertex_color_use_as_albedo!=shown:
                wrong.append(material.resource_name)
    return [wrong,count]

func _run() -> void:
    _model("body",_mesh(BODY),14,SHADED)
    _ends_and_sides(_mesh(BODY))
    _model("door",_mesh(DOOR),3,PAINTED)
    var off := MobileQuality.wanted() # as 0.39.0: the paint without its vertex colours
    for arg in OS.get_cmdline_user_args():
        off = off or (arg.begins_with("--gfx-disable=") and "van_shade" in arg.trim_prefix("--gfx-disable=").split(","))
    var game: Node3D = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    for i in 60:
        await physics_frame
    for part: Array in [["the van with its door",game.body_art,ON_THE_VAN],["its door",game.taxi.door_art,1]]:
        var seen := _surfaces(part[1],not off)
        check(seen[0].is_empty() and seen[1]==part[2],"%s: shade %s on %d surfaces, wrong %s" % [part[0],"off" if off else "on",seen[1],seen[0]])
    for body: Node in [game.garage.parked[0],game.mountain_fleet.stock_art]:
        var seen := _surfaces(body,not off)
        check(seen[0].is_empty(),"%s: what has a shade shows it as the van does, on %d surfaces, wrong %s" % [body.name,seen[1],seen[0]])
    # Every paint: the two-tone one builds a mesh of its own.
    for paint in 4:
        Variants.decorate(game.body_art,game.garage.wheels,game.taxi.door_art,paint)
        var seen := _surfaces(game.body_art,not off)
        check(seen[0].is_empty() and seen[1]==ON_THE_VAN,"paint %d keeps it: %d surfaces, wrong %s" % [paint,seen[1],seen[0]])
    await _washed(game)
    # The shower has just sounded. The audio thread lets go of a freed sound on its next mix, in real
    # time; with --fixed-fps the frames pass faster than that and the sound counts as leaked at exit.
    game.queue_free()
    for i in 3:
        OS.delay_msec(100)
        await process_frame
    print("GFX_VAN_SHADE failures=",failures)
    quit(1 if failures else 0)
