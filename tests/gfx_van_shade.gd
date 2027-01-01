extends SceneTree
## The baked shade of the van body (art/tools/bake_van_shade.py): which surfaces carry vertex colours,
## how dark they are, and that every body in the game shows them or, on a phone profile and with
## --gfx-disable=van_shade, none.
## Run plain, with -- --mobile-quality and with -- --gfx-disable=van_shade. Run with --fixed-fps 120.
const Variants = preload("res://van_variants.gd")
const BODY = preload("res://art/van_body.glb")
const MobileQuality = preload("res://mobile_quality.gd")
const WashLayout = preload("res://mud_wash_layout.gd")
const PAINTED := ["olive"]
const SHADED := ["olive","bumper","underside","steel"]
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func _colours(mesh: Mesh, surface: int) -> PackedColorArray:
    var colours: Variant = mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]
    return PackedColorArray() if colours==null else colours

func _model() -> void:
    var body := BODY.instantiate()
    var mesh: Mesh = (body.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D).mesh
    check(mesh.get_surface_count()==14,"the body keeps its 14 surfaces: %d" % mesh.get_surface_count())
    var wrong := []
    var darkest := 1.0
    var lightest := 0.0
    var tinted := 0
    var upper := 1.0
    for i in mesh.get_surface_count():
        var label: String = mesh.surface_get_material(i).resource_name
        var colours := _colours(mesh,i)
        if label=="cabin": # its colours are its paint
            continue
        if (label in SHADED)==colours.is_empty():
            wrong.append(label)
        var points: PackedVector3Array = mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
        for v in colours.size():
            darkest = minf(darkest,colours[v].r)
            lightest = maxf(lightest,colours[v].r)
            tinted += int(maxf(absf(colours[v].r-colours[v].g),absf(colours[v].r-colours[v].b))>0.001)
            if points[v].y>0.8:
                upper = minf(upper,colours[v].r)
    check(wrong.is_empty(),"structure is shaded; glass, lamps, mirrors and plate are not: %s" % [wrong])
    # Linear shares of the light: never black, never brighter than the paint.
    check(darkest>=0.34 and darkest<0.55 and lightest<=1.0 and tinted==0,"a grey shade from %.2f to %.2f" % [darkest,lightest])
    # Above the arches a shade on the large panels reads as dirt.
    check(upper>0.95,"nothing is shaded above the sills: %.2f" % upper)
    # On the doors, the rear corners and the nose a few dark vertices smear over big triangles.
    var ends := _darkest_of_the_ends(mesh)
    check(ends[0]>0.98 and ends[1]>0,"painted panels that face back or front are clean: %.2f on %d triangles" % [ends[0],ends[1]])
    var sides := _darkest_of_the_sides(mesh)
    check(sides<0.6,"arches and sills keep their shade: %.2f" % sides)
    body.free()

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
    _model()
    var off := MobileQuality.wanted() # as 0.39.0: the paint without its vertex colours
    for arg in OS.get_cmdline_user_args():
        off = off or (arg.begins_with("--gfx-disable=") and "van_shade" in arg.trim_prefix("--gfx-disable=").split(","))
    var game: Node3D = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    for i in 60:
        await physics_frame
    for body: Node in [game.body_art,game.garage.parked[0],game.mountain_fleet.stock_art]:
        var seen := _surfaces(body,not off)
        check(seen[0].is_empty() and seen[1]>=SHADED.size(),"%s: shade %s on %d surfaces, wrong %s" % [body.name,"off" if off else "on",seen[1],seen[0]])
    # Every paint: the two-tone one builds a mesh of its own.
    for paint in 4:
        Variants.decorate(game.body_art,game.garage.wheels,game.taxi.door_art,paint)
        var seen := _surfaces(game.body_art,not off)
        check(seen[0].is_empty() and seen[1]>=SHADED.size(),"paint %d keeps it: %d surfaces, wrong %s" % [paint,seen[1],seen[0]])
    await _washed(game)
    # The shower has just sounded. The audio thread lets go of a freed sound on its next mix, in real
    # time; with --fixed-fps the frames pass faster than that and the sound counts as leaked at exit.
    game.queue_free()
    for i in 3:
        OS.delay_msec(100)
        await process_frame
    print("GFX_VAN_SHADE failures=",failures)
    quit(1 if failures else 0)
