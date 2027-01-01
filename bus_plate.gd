extends RefCounted
## The number plate of a bus: a black board with the number of the route behind the right half of the windscreen, in
## its lower outer corner. Bright during a lap, dim without one. No light source: the number is unshaded, so it is
## seen at night by itself. The nose of the model is -Z, the number looks there.
## make(number) -> Node3D  dim; add it to the body of a van at its origin.
## set_lit(plate, on), set_number(plate, number)
const PLACE := Vector3(0.58,1.13,-1.735) # in the body
## Leans back and turns out like the glass, 3 cm behind it. Upright, the upper outer corner would stick out: the
## windscreen is z = 0.1189 x^2 + 0.4920 y - 2.3703, it leans and bends back to the pillar.
const LEAN := Vector3(0.455,-0.13,0.0)
const BOARD := Vector3(0.26,0.14,0.008)
const BOARD_COLOR := Color("#0b0c0d")
const BRIGHT := Color("#ffb84a")
const DIM := Color("#7a6238")
const DIGIT := 0.11 # m
const FONT_SIZE := 96
const DIGIT_SHARE := 0.714 # height of a digit of the default font by its size
const DIGIT_DROP := 0.031 # the middle of a digit is lower than that of its line, by the size

static var _mesh: BoxMesh

static func make(number: int) -> Node3D:
    if _mesh==null:
        var black := StandardMaterial3D.new()
        black.albedo_color = BOARD_COLOR
        black.roughness = 0.9
        _mesh = BoxMesh.new()
        _mesh.size = BOARD
        _mesh.material = black
    var plate := Node3D.new()
    plate.name = "BusPlate"
    plate.position = PLACE
    plate.rotation = LEAN
    var board := MeshInstance3D.new()
    board.name = "Board"
    board.mesh = _mesh
    board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    plate.add_child(board)
    var label := Label3D.new()
    label.name = "Number"
    label.font_size = FONT_SIZE
    label.pixel_size = DIGIT/(FONT_SIZE*DIGIT_SHARE)
    label.outline_size = 0
    label.offset.y = FONT_SIZE*DIGIT_DROP
    # A transparent text behind the transparent glass would be drawn in the wrong order.
    label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
    label.double_sided = false
    label.rotation.y = PI
    label.position.z = -BOARD.z*0.5-0.002
    label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    plate.add_child(label)
    set_number(plate,number)
    set_lit(plate,false)
    return plate

static func set_lit(plate: Node3D, on: bool) -> void:
    (plate.get_node("Number") as Label3D).modulate = BRIGHT if on else DIM

static func set_number(plate: Node3D, number: int) -> void:
    (plate.get_node("Number") as Label3D).text = str(number)
