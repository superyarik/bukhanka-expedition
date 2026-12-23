extends Node3D
## Tail, brake, turn, fog and reversing lamps on a trailer's rear corners. The glass sits just behind the
## rear edge of the trailer's own frame or deck; the cargo (car, boat, bike) is ignored.
## Left and right are the driver's, with the trailer hitched behind the van, so the
## driver's left is local +X. The van's lamps are the source (`mirror`).
const TAIL_COLOR := Color("#ff2919")
const BLINKER_COLOR := Color("#ff991c")
const REVERSE_COLOR := Color("#fff9e8")
const PANE := Vector3(0.18,0.12,0.03)
## Gap from the outer frame edge to the lamp block, and between its two panes.
const EDGE_INSET := 0.10
const PANE_GAP := 0.01
## The fog lamp (driver's left) and the reversing lamp (right) stand apart from the stop
## lamps, this much nearer to the middle.
const FOG_OFFSET := 0.26
const REAR_SLICE := 0.15
const FRAME_NODE := "TrailerFrame"
var panes := {}
var materials := {}
var levels := {}

## Builds the lamp set for `trailer`; call after its art exists.
static func attach(trailer: RigidBody3D) -> Node3D:
    var made: Node3D = load("res://trailer_lamps.gd").new()
    made.name = "TrailerLamps"
    trailer.add_child(made)
    made._build(_frame_bounds(trailer))
    return made

## Box, in trailer space, around the rear beam: the last REAR_SLICE metres of the frame group. The
## wings and the deck further forward are wider and higher, lamps placed by them hang in the air.
static func _frame_bounds(trailer: Node3D) -> AABB:
    var frame := trailer.get_node_or_null(FRAME_NODE) as Node3D
    var inverse := trailer.global_transform.affine_inverse()
    var points := PackedVector3Array()
    var rear := INF
    var source: Node3D = frame if frame != null else trailer
    for m in source.find_children("*","MeshInstance3D",true,false):
        for p in inverse*(m as MeshInstance3D).global_transform*(m as MeshInstance3D).mesh.get_faces():
            points.append(p)
            rear = minf(rear,p.z)
    var box := AABB()
    var first := true
    for p in points:
        if p.z < rear+REAR_SLICE:
            box = AABB(p,Vector3.ZERO) if first else box.expand(p)
            first = false
    return box

func _build(bounds: AABB) -> void:
    var z := bounds.position.z-PANE.z*0.5
    var y := bounds.get_center().y
    # One block per corner: tail glass inboard, amber turn glass outboard, edge-aligned.
    var outer := bounds.size.x*0.5-EDGE_INSET
    var blinker_x := outer-PANE.x*0.5
    var tail_x := blinker_x-PANE.x-PANE_GAP
    for side in ["l","r"]:
        var dir := 1.0 if side=="l" else -1.0
        _pane("tail_"+side,Vector3(dir*tail_x,y,z),TAIL_COLOR)
        _pane("blinker_"+side,Vector3(dir*blinker_x,y,z),BLINKER_COLOR)
    _pane("fog",Vector3(tail_x-FOG_OFFSET,y,z),TAIL_COLOR)
    _pane("reverse",Vector3(FOG_OFFSET-tail_x,y,z),REVERSE_COLOR)

func _pane(id: String, at: Vector3, tint: Color) -> void:
    var material := StandardMaterial3D.new()
    material.albedo_color = tint.darkened(0.55)
    material.roughness = 0.25
    material.emission_enabled = true
    material.emission = tint
    material.emission_energy_multiplier = 0.0
    var box := BoxMesh.new()
    box.size = PANE
    box.material = material
    var node := MeshInstance3D.new()
    node.name = "Pane_"+id
    node.mesh = box
    node.position = at
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(node)
    panes[id] = node
    materials[id] = material
    levels[id] = 0.0

func _glow(id: String, strength: float) -> void:
    if is_equal_approx(float(levels[id]),strength):
        return
    levels[id] = strength
    (materials[id] as StandardMaterial3D).emission_energy_multiplier = strength

func energy(id: String) -> float:
    return float(levels.get(id,0.0))

## World position of a pane, for placement checks.
func pane_position(id: String) -> Vector3:
    return (panes[id] as Node3D).global_position

## Copies the van's lamp energies; fog (left) and reversing (right) lamps are separate ones.
func mirror(source: Node3D) -> void:
    var tail: float = source.energy("rear") # one lamp per side: tail and stop together
    _glow("tail_l",tail)
    _glow("tail_r",tail)
    _glow("fog",source.energy("fog_rear"))
    _glow("reverse",source.energy("reverse"))
    _glow("blinker_l",source.energy("blinker_l"))
    _glow("blinker_r",source.energy("blinker_r"))

func darken() -> void:
    for id: String in levels:
        _glow(id,0.0)
