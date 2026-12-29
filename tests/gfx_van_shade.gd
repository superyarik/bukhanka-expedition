extends SceneTree
## The baked shade of the van body (art/tools/bake_van_shade.py): which surfaces carry vertex colours,
## how dark they are, and that every body in the game shows them or, with --gfx-disable=van_shade, none.
## Run plain, with -- --mobile-quality and with -- --gfx-disable=van_shade. Run with --fixed-fps 120.
const Variants = preload("res://van_variants.gd")
const BODY = preload("res://art/bukhanka_body.glb")
const SHADED := ["olive","olive trim","underside","mud flap","roof olive","rubber","steel dark","steel",
    "seam","bumper","black cavity","grille mesh"]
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
    check(mesh.get_surface_count()==34,"the body keeps its 34 surfaces: %d" % mesh.get_surface_count())
    var wrong := []
    var darkest := 1.0
    var lightest := 0.0
    var tinted := 0
    var upper := 1.0
    for i in mesh.get_surface_count():
        var label: String = mesh.surface_get_material(i).resource_name
        var colours := _colours(mesh,i)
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
    body.free()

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
    var off := false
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
    print("GFX_VAN_SHADE failures=",failures)
    quit(1 if failures else 0)
