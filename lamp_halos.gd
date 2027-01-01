extends Node
## A soft additive square on every lit lamp, at night, instead of the engine's glow: switching that
## one on moves half the pixels of a night frame, and the Compatibility buffer cannot tell a lamp from
## snow. A halo lights nothing. The lamps stay the owners: a halo only reads their energy.
const SHADER = preload("res://lamp_halo.gdshader")
const VAN_LAMPS := ["head","tail","stop","rear","reverse"]
## Trailer pane -> the kind of lamp it is.
const TRAILER_LAMPS := {"tail_l":"tail","tail_r":"tail","reverse":"reverse"}
## Width of the square in metres, and its strength for a lamp at full energy.
const SIZE := {"head":0.62,"tail":0.46,"stop":0.46,"rear":0.46,"reverse":0.46}
const GAIN := {"head":0.45,"tail":0.85,"stop":0.85,"rear":0.85,"reverse":0.6}
const TINT := {"head":Color("#fff1d8"),"tail":Color("#ff2919"),"stop":Color("#ff2919"),"rear":Color("#ff2919"),"reverse":Color("#eaf3ff")}
## The energy of a stop or a head lamp; a tail lamp has less and so a fainter halo.
const FULL_ENERGY := 2.85
const APART := 0.03 # m between the glass of two lamps

var lamps: Node3D # vehicle_lamps.gd
var mesh := QuadMesh.new()
## One per lamp group of one vehicle: {root, id, source, material, strength, nodes}.
var entries: Array[Dictionary] = []

func setup(van_lamps: Node3D, body: Node3D, big_bodies: Array, trailer_sets: Dictionary) -> void:
    lamps = van_lamps
    mesh.size = Vector2.ONE
    if is_instance_valid(body):
        add_skin(body)
    for skin: Node3D in big_bodies:
        add_skin(skin)
    for trailer: Node3D in trailer_sets:
        var set_of_lamps: Node3D = trailer_sets[trailer]
        for pane: String in TRAILER_LAMPS:
            var at: Vector3 = trailer.to_local(set_of_lamps.pane_position(pane))
            _add(trailer,pane,TRAILER_LAMPS[pane],set_of_lamps,[at])

## A vehicle's skin, after its lenses are registered with the lamps. The lamps are found where their
## glass is: a halo on every piece of glass of a group, but not on a small one beside a large one, which
## is the white half of a corner lamp that burns with the headlamp over it.
func add_skin(skin: Node3D) -> void:
    var parts := skin.find_children("*","MeshInstance3D",true,false)
    var inverse := skin.global_transform.affine_inverse()
    for id: String in VAN_LAMPS:
        var glass: Array = lamps.groups.get(id,[])
        var pieces: Array[AABB] = [] # in the skin's frame
        for part: MeshInstance3D in parts:
            for surface in part.mesh.get_surface_count():
                if not part.get_active_material(surface) in glass:
                    continue
                var arrays := part.mesh.surface_get_arrays(surface)
                var points: PackedVector3Array = inverse*part.global_transform*arrays[Mesh.ARRAY_VERTEX]
                var used: Variant = arrays[Mesh.ARRAY_INDEX]
                var corners: Array = used if used!=null and used.size()>0 else range(points.size())
                for i in range(0,corners.size(),3):
                    _join(pieces,AABB(points[corners[i]],Vector3.ZERO).expand(points[corners[i+1]]).expand(points[corners[i+2]]))
        var largest := 0.0
        for box in pieces:
            largest = maxf(largest,box.size.x*box.size.y)
        pieces = pieces.filter(func(box: AABB) -> bool: return box.size.x*box.size.y>largest*0.25)
        if not pieces.is_empty():
            _add(skin,id,id,lamps,pieces.map(func(box: AABB) -> Vector3: return box.get_center()))

static func _join(pieces: Array[AABB], piece: AABB) -> void:
    for i in pieces.size():
        if pieces[i].grow(APART).intersects(piece):
            _join(pieces,piece.merge(pieces.pop_at(i))) # it may reach another one now
            return
    pieces.append(piece)

func _add(root: Node3D, id: String, kind: String, source: Node, places: Array) -> void:
    var material := ShaderMaterial.new()
    material.shader = SHADER
    material.set_shader_parameter("tint",TINT[kind])
    material.set_shader_parameter("size",SIZE[kind])
    var nodes: Array[MeshInstance3D] = []
    for at: Vector3 in places:
        var node := MeshInstance3D.new()
        node.name = "Halo_"+id
        node.mesh = mesh
        node.material_override = material
        node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        # The square turns to the camera and stands out of its lamp, beyond its flat mesh box.
        node.extra_cull_margin = 0.6
        node.position = at
        # +Z of the node is the way the lamp looks. A front lamp looks to -Z, and so do all of a
        # trailer's lamps: its rear is its -Z.
        node.rotation.y = PI if at.z<0.0 or source!=lamps else 0.0
        node.visible = false
        root.add_child(node)
        nodes.append(node)
    entries.append({"root":root,"id":id,"kind":kind,"source":source,"material":material,"strength":0.0,"nodes":nodes})

## The halos are children of the vehicles: call it before this node goes alone.
func clear() -> void:
    for entry in entries:
        for node: MeshInstance3D in entry.nodes:
            node.free()
    entries.clear()

## Follows the lamps; by day a halo would only be haze, so it comes with the night.
func update(night: float) -> void:
    var dark := smoothstep(0.0,0.52,night)
    for entry in entries:
        var strength: float = dark*GAIN[entry.kind]*minf(entry.source.energy(entry.id)/FULL_ENERGY,1.0)
        if is_equal_approx(strength,entry.strength):
            continue
        entry.strength = strength
        entry.material.set_shader_parameter("strength",strength)
        for node: MeshInstance3D in entry.nodes:
            node.visible = strength>0.0

## For checks: how strong the halos of one group of a vehicle are seen, and where they stand.
func strength(root: Node3D, id: String) -> float:
    for entry in entries:
        if entry.root==root and entry.id==id and entry.nodes[0].is_visible_in_tree():
            return entry.strength
    return 0.0

func places(root: Node3D, id: String) -> Array:
    for entry in entries:
        if entry.root==root and entry.id==id:
            return entry.nodes.map(func(node: MeshInstance3D) -> Vector3: return node.position)
    return []
