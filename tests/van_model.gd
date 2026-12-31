extends SceneTree
## The models that art/tools/build_van.py makes: what they cost, that they fit the van of the game,
## and that nothing in the files names a make or the place they come from.
const AxleArt = preload("res://axle_art.gd")
const ShaderWarmup = preload("res://shader_warmup.gd")
const VanGrime = preload("res://van_grime.gd")
const WHEEL := "res://art/van_wheel.glb"
const OLD_WHEEL := "res://art/bukhanka_wheel.glb"
const RADIUS := 0.36 # of the physics
const WIDTH := 0.224 # of the tyre
const TAKEN_BACK := 0.1625 # the hub of the former wheel; the thruster of a folded wheel sits at 0.165
## Read from the right: these words must not stand in the repository themselves.
const FORBIDDEN := ["zau","зау","ksvonaylu","ксвоньялу","599093","nilmerg","dranysiv","toirtap"]
## Where a file was made is nobody's business either.
const TRACES := ["/users/","/home/","\\","file:",".blend",".glb",".png","lod0","lod1","lod2","v10"]
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func _run() -> void:
    if ResourceLoader.exists(WHEEL):
        wheel_budget()
        wheel_fits()
        wheel_is_everywhere()
    else:
        check(false,"wheel_budget, wheel_fits: there is no "+WHEEL)
    no_brand([WHEEL])
    print("VAN_MODEL failures=",failures)
    quit(int(failures != 0))

func only_mesh(path: String) -> MeshInstance3D:
    var scene: Node = load(path).instantiate()
    var parts := scene.find_children("*","MeshInstance3D",true,false)
    if scene is MeshInstance3D:
        parts.append(scene)
    check(parts.size() == 1,"%s is one mesh: %d" % [path.get_file(),parts.size()])
    root.add_child(scene)
    return parts[0]

func points(mesh: Mesh, surface: int) -> PackedVector3Array:
    return mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]

func from_axis(p: Vector3) -> float:
    return Vector2(p.y,p.z).length()

func wheel_budget() -> void:
    var part := only_mesh(WHEEL)
    var mesh := part.mesh
    check(part.name == &"VanWheel","wheel_budget: the node is %s" % part.name)
    var names: Array = range(mesh.get_surface_count()).map(func(i: int) -> String: return mesh.surface_get_material(i).resource_name)
    check(names == ["rubber","rim"],"wheel_budget: two surfaces, the tyre and what takes the paint: %s" % [names])
    var triangles := 0
    for i in mesh.get_surface_count():
        triangles += mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX].size()/3
    check(triangles <= 1850,"wheel_budget: %d triangles, at most 1850" % triangles)
    # The door of the van has plain materials seen from both sides, as the wheel has: one shader for all.
    var known := {}
    var door := only_mesh_of("res://art/bukhanka_taxi_door.glb")
    for i in door.get_surface_count():
        known[[ShaderWarmup._shader_of(door.surface_get_material(i)),door.surface_get_format(i)]] = true
    for i in mesh.get_surface_count():
        var material := mesh.surface_get_material(i) as StandardMaterial3D
        check(known.has([ShaderWarmup._shader_of(material),mesh.surface_get_format(i)]),"wheel_budget: %s needs no shader and no vertex format of its own" % names[i])
        check(material.albedo_texture == null and material.normal_texture == null,"wheel_budget: %s has no texture" % names[i])
        check(VanGrime.Tires.has(names[i]),"wheel_budget: %s takes the mud" % names[i])
    check(VanGrime.Tires.size() == names.size(),"wheel_budget: the mud asks for no surface that is gone: %s" % [VanGrime.Tires])
    part.queue_free()

func only_mesh_of(path: String) -> Mesh:
    var scene: Node = load(path).instantiate()
    var mesh: Mesh = scene.find_children("*","MeshInstance3D",true,false)[0].mesh if not scene is MeshInstance3D else scene.mesh
    scene.free()
    return mesh

func wheel_fits() -> void:
    var part := only_mesh(WHEEL)
    check(part.global_transform.is_equal_approx(Transform3D.IDENTITY),"wheel_fits: the axis is the X axis of the wheel")
    var mesh := part.mesh
    var tyre := points(mesh,0)
    var rim := points(mesh,1)
    var reach := 0.0
    var wide := 0.0
    var top := 0
    var foot := INF
    for p in tyre:
        reach = maxf(reach,from_axis(p))
        if from_axis(p) > 0.2:
            wide = maxf(wide,absf(p.x))
        if absf(p.x) < 0.09 and from_axis(p) > 0.3:
            foot = minf(foot,from_axis(p))
            top += int(from_axis(p) > RADIUS-0.002)
    check(absf(reach-RADIUS) <= 0.002,"wheel_fits: the radius is %.4f m" % reach)
    check(absf(wide*2.0-WIDTH) <= 0.004,"wheel_fits: the tyre is %.3f m wide" % (wide*2.0))
    check(top >= 100 and RADIUS-foot >= 0.012 and RADIUS-foot <= 0.022,"wheel_fits: the tread is modelled: lugs of %.0f mm with their feet in the tyre" % ((RADIUS-foot)*1000.0))
    var hub := 0.0
    for p in rim+tyre:
        if from_axis(p) <= AxleArt.TUBE:
            hub = maxf(hub,absf(p.x))
    # The beam ends at 0.60 m from the middle of the van, the centre of the wheel is at 0.74.
    var gap := AxleArt.HUB-hub-AxleArt.BEAM
    check(gap <= -0.005 and hub <= TAKEN_BACK,"wheel_fits: the hub goes %.1f mm over the end of the beam (hub to %.4f m)" % [-gap*1000.0,hub])
    # The game takes the same mesh on the left and on the right and turns neither.
    var there := {}
    for p in rim:
        there[Vector3i((p*2000.0).round())] = true
    var alone := 0
    for p in rim:
        var twin := Vector3i((Vector3(-p.x,p.y,p.z)*2000.0).round())
        var found := false
        for i in 27:
            found = found or there.has(twin+Vector3i(i%3-1,floori(i/3.0)%3-1,floori(i/9.0)-1))
        alone += int(not found)
    check(alone == 0,"wheel_fits: the disc has its outer side on both sides: %d points without a twin" % alone)
    part.queue_free()

func wheel_is_everywhere() -> void:
    var paths := [load("res://lab.gd").WHEEL_PATH]
    for user: String in ["garage_fleet.gd:WHEEL","mountain_fleet.gd:STOCK_WHEEL","van_variants.gd:STOCK_WHEEL"]:
        paths.append(load("res://"+user.get_slice(":",0)).get_script_constant_map()[user.get_slice(":",1)].resource_path)
    check(paths.all(func(path: String) -> bool: return path == WHEEL),"every van and the spare have this wheel: %s" % [paths])
    check(not FileAccess.file_exists(OLD_WHEEL),"the former wheel is in no package")

## Every key and every text of the description of a GLB.
func texts(value: Variant, found := PackedStringArray()) -> PackedStringArray:
    if value is Dictionary:
        for key: Variant in value:
            found.append(str(key))
            texts(value[key],found)
    elif value is Array:
        for item: Variant in value:
            texts(item,found)
    elif value is String:
        found.append(value)
    return found

func broken(all: PackedStringArray) -> Array:
    var words: Array = FORBIDDEN.map(func(word: String) -> String: return word.reverse())+TRACES
    return Array(all).filter(func(text: String) -> bool: return words.any(func(word: String) -> bool: return text.to_lower().contains(word)))

func no_brand(files: Array) -> void:
    check(broken(PackedStringArray(["rubber","A "+FORBIDDEN[0].reverse().to_upper()+" wheel"])).size() == 1,"no_brand: a make would be found")
    for path: String in files:
        var bytes := FileAccess.get_file_as_bytes(path)
        if bytes.size() < 20:
            check(false,"no_brand: there is no "+path)
            continue
        var length := bytes.decode_u32(12)
        var head: Variant = JSON.parse_string(bytes.slice(20,20+length).get_string_from_utf8())
        var all := texts(head)
        check(head is Dictionary and all.size() > 10 and broken(all).is_empty(),"no_brand: %d texts in %s, bad ones %s" % [all.size(),path.get_file(),broken(all)])
        check(not all.has("extras") and not head.has("images"),"no_brand: %s has no extras and no picture" % path.get_file())
