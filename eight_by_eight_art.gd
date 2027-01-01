extends RefCounted
## Model reference: the Bukhanka van and the Golovastik flatbed shells on the same balloon-tyred chassis. Both wear the
## body of the ordinary van (`art/tools/build_eight_by_eight_game.py`), LIFT higher.
## Local -Z is forward, and wheel instances are centered and rotate about X.

const VAN := preload("res://art/bukhanka_8x8_van.glb")
const CAB := preload("res://art/bukhanka_8x8_cab.glb")
const TYRE := preload("res://art/bukhanka_8x8_wheel.glb")
const LIFT := Vector3(0,0.3,0)

static func body(variant: int) -> Node3D:
    var skin := (CAB if variant==1 else VAN).instantiate() as Node3D
    if variant==1:
        skin.add_child(gifts(),true)
    return skin

## Where the wiper rig sits on a shell: the stock pair raised with the body. Both GLBs already carry that
## pair; `WinterWeather.add_wipers` uses it as the fallback mount for a skin without one.
static func wiper_mount(_variant: int) -> Transform3D:
    return Transform3D(Basis.IDENTITY,LIFT)

## Tow ball centre in car coordinates. Both shells carry the same rear tow-hook housing on the
## frame (x +-0.155, y 0.19..0.37, z 2.03..2.26), so the ball sits on a bracket plate that
## runs back from it: plate top y 0.335, ball bottom just inside the plate.
static func hitch_point(_variant: int) -> Vector3:
    return Vector3(0,0.37,2.44)

## Bracket boxes relative to the ball: [centre, size]. The plate overlaps the hook housing at
## its front end and carries the ball on a short neck.
static func hitch_bracket() -> Array:
    return [[Vector3(0,-0.07,-0.12),Vector3(0.16,0.07,0.32)],[Vector3(0,-0.02,0),Vector3(0.05,0.04,0.05)]]

static func wheel() -> Node3D:
    return TYRE.instantiate() as Node3D

## Lamp points in car coordinates, on the lenses of the GLBs (`vanlamp_*`, `Tail lamp`). Variant -1 is the
## stock van from `lab.gd`, see the points in `art/tools/build_van.py`; the lamps of its body are LIFT higher on the 8×8.
## The models have all their lamps but the fog lamps and, on the flatbed, the white one and the amber ones at the rear.
## `head` is a little ahead of the lens so the beam never starts inside the body.
## `reverse` and `fog_rear` follow photos of real vans: one white lamp on the left rear door beside
## the plate (on the flatbed: beside the left cluster), one red fog lamp hung under the left half of
## the rear bumper. `fog`: round lamps standing on the front bumper of the stock van, between grille and
## corner lamp (`fog_round`), rectangular ones under the bumper of the 8×8.
static func lamp_mounts(variant: int) -> Dictionary:
    var lift := Vector3.ZERO if variant<0 else LIFT
    var head: Array[Vector3] = [Vector3(-0.596,0.676,-2.075)+lift,Vector3(0.596,0.676,-2.075)+lift]
    var tail: Array[Vector3] = [Vector3(-0.839,0.615,2.144)+lift,Vector3(0.839,0.615,2.144)+lift]
    var reverse := Vector3(-0.430,0.697,2.180)+lift
    if variant<0:
        return {"head":head,"tail":tail,"fog":[Vector3(-0.505,0.425,-2.17),Vector3(0.505,0.425,-2.17)] as Array[Vector3],"fog_round":true,
            "fog_rear":Vector3(-0.826,0.150,2.16),"reverse":reverse,"tail_z":2.15}
    var fog: Array[Vector3] = [Vector3(-0.42,0.40,-2.27),Vector3(0.42,0.40,-2.27)]
    if variant==1:
        # The flatbed has only the bumper lamps: red and white lenses on its rear bumper.
        return {"head":head,"tail":[Vector3(-0.75,0.55,2.296),Vector3(0.75,0.55,2.296)] as Array[Vector3],
            "fog":fog,"fog_round":false,"fog_rear":Vector3(-0.42,0.42,2.27),"reverse":Vector3(-0.55,0.56,2.30),"tail_z":2.30}
    return {"head":head,"tail":tail,"fog":fog,"fog_round":false,"fog_rear":Vector3(-0.42,0.42,2.27),"reverse":reverse,"tail_z":2.15}

## Where the exhaust leaves, in the frame of the body, +Z the way out. The stock van: the end of its pipe under the
## rear bumper (`art/tools/build_van.py`). The 8×8 models have no pipe: from under the left half of the rear
## bumper, between the rail of the frame and the tow hook.
static func exhaust_mount(variant: int) -> Transform3D:
    return Transform3D(Basis.IDENTITY,Vector3(-0.559,0.009,2.15) if variant<0 else Vector3(-0.33,0.25,2.17))

## Hover kit for `CyberFlight.configure`, in car coordinates. Variant -1 is the stock van with
## the original flight values. `pods`: centres of the wheels folded flat, each with a thruster on its lower face. `sweep`: the clearance box cast before
## every move, centred 0.93 m above the axle line. `face`/`rim`: half the wheel width
## and the rim radius, for the thruster. `footprint`: half-extents of the rectangle sampled under
## the wheels before touchdown.
static func flight_profile(variant: int) -> Dictionary:
    if variant<0:
        return {"pods":[Vector3(-0.80,-0.03,-1.15),Vector3(-0.80,-0.03,1.15),Vector3(0.80,-0.03,-1.15),Vector3(0.80,-0.03,1.15)] as Array[Vector3],
            "spills":[0,1,2,3] as Array[int],
            "sweep":Vector3(1.75,1.48,4.0),"face":0.165,"rim":0.235,"footprint":Vector2(0.73,1.15)}
    # Both bodies share the chassis. Every wheel lies flat under its own axle end (x ±0.98,
    # z ±1.69 and ±0.64), just below the frame, ordered left then right per axle from the front.
    # Only the outer axles (pods 0, 1, 6, 7) carry a ground light: the car already lights two
    # headlight beams and the tail pool, and an object takes at most 8 lights. The sweep follows
    # the physics hull from `lab._make_eight_hull` (1.94 m wide, y 0.04..1.89, 4.37 m long).
    var pods: Array[Vector3] = []
    for z in [-1.69,-0.64,0.64,1.69]:
        pods.append(Vector3(-0.98,-0.34,z))
        pods.append(Vector3(0.98,-0.34,z))
    return {"pods":pods,"spills":[0,1,6,7] as Array[int],
        "sweep":Vector3(1.86,1.74,4.24),"face":0.325,"rim":0.27,"footprint":Vector2(0.98,1.69)}

static func _glass(tint: Color) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = tint.darkened(0.45)
    material.roughness = 0.25
    material.emission_enabled = true
    material.emission = tint
    material.emission_energy_multiplier = 0.0
    return material

static func _piece(skin: Node3D, label: String, mesh: Mesh, material: StandardMaterial3D, p: Vector3, tilt: Vector3) -> void:
    mesh.surface_set_material(0,material)
    var node := MeshInstance3D.new()
    node.name = label
    node.mesh = mesh
    node.position = p
    node.rotation = tilt
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    skin.add_child(node,true)

static var _fluting := {}

## Glow pattern of a round headlamp: bright centre, darker vertical flutes and rim, so a lit
## lens still reads as glass and not as a flat white disc. fluted() of art/tools/build_van.py has the same rule for the
## lenses of the parked vans. `tint`: the colour of the glow, which a lens then needs no colour of its own for.
static func fluting(tint := Color.WHITE) -> ImageTexture:
    if not _fluting.has(tint):
        var half := 48
        var corner := Image.create_empty(half,half,false,Image.FORMAT_RGB8)
        for y in half:
            for x in half:
                var p := Vector2(x+0.5,y+0.5)/half-Vector2.ONE
                var core := 1.0-smoothstep(0.10,0.95,p.length())
                var flute := 0.72+0.28*cos(p.x*PI*7.0)
                var bar := 0.72 if absf(absf(p.y)-0.42)<0.03 else 1.0
                var v := (0.13+0.87*core)*flute*bar
                corner.set_pixel(x,y,Color(v,v,v)*tint) # as the renderer multiplies them, before it decodes
        var image := Image.create_empty(half*2,half*2,false,Image.FORMAT_RGB8) # the four corners are alike
        for at: Vector2i in [Vector2i(0,0),Vector2i(1,0),Vector2i(1,1),Vector2i(0,1)]:
            image.blit_rect(corner,Rect2i(0,0,half,half),at*half)
            if at.x==at.y:
                corner.flip_x()
            else:
                corner.flip_y()
        image.generate_mipmaps()
        _fluting[tint] = ImageTexture.create_from_image(image)
    return _fluting[tint]

## Flat round glass in the x-y plane, facing -Z, with 0..1 UVs for `fluting()`.
static func round_glass(radius: float) -> ArrayMesh:
    var tool := SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    tool.set_normal(Vector3.FORWARD)
    for i in 28:
        for a: float in [-1.0,i*TAU/28.0,(i+1)*TAU/28.0]:
            var p := Vector2.ZERO if a<0.0 else Vector2(cos(a),sin(a))
            tool.set_uv(p*0.5+Vector2(0.5,0.5))
            tool.add_vertex(Vector3(p.x*radius,p.y*radius,0))
    return tool.commit()

## Flat rectangular glass in the x-y plane, facing -Z; its UVs take the flutes around the centre.
static func flat_glass(size: Vector2) -> ArrayMesh:
    var tool := SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    tool.set_normal(Vector3.FORWARD)
    for c: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,-1),Vector2(1,1),Vector2(-1,1)]:
        tool.set_uv(Vector2(0.5+c.x*0.30,0.5+c.y*0.15))
        tool.add_vertex(Vector3(c.x*size.x*0.5,c.y*size.y*0.5,0))
    return tool.commit()

static func _casing(color: Color, metal: float) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.metallic = metal
    material.roughness = 0.35
    return material

static func _box(size: Vector3) -> BoxMesh:
    var mesh := BoxMesh.new()
    mesh.size = size
    return mesh

static func _ring(inner: float, outer: float) -> TorusMesh:
    var mesh := TorusMesh.new()
    mesh.inner_radius = inner
    mesh.outer_radius = outer
    mesh.rings = 28
    mesh.ring_segments = 8
    return mesh

## Case and bracket of a front fog lamp: round with a chrome bezel, standing on its bracket, or
## rectangular, hanging from it. The origin is the glass centre. This one and the rear one are copied by hand for the
## parked vans, with their places: coded() of art/tools/build_van.py.
static func fog_front_case(is_round: bool) -> Node3D:
    var root := Node3D.new()
    root.name = "FogCaseRound" if is_round else "FogCaseFlat"
    var black := _casing(Color("#1b1e20"),0.2)
    if not is_round:
        _piece(root,"Case",_box(Vector3(0.185,0.10,0.06)),black,Vector3(0,0,0.032),Vector3.ZERO)
        _piece(root,"Bracket",_box(Vector3(0.035,0.07,0.02)),black,Vector3(0,0.075,0.035),Vector3.ZERO)
        return root
    var pot := CylinderMesh.new()
    pot.top_radius = 0.078
    pot.bottom_radius = 0.052
    pot.height = 0.07
    pot.radial_segments = 24
    pot.rings = 1
    _piece(root,"Pot",pot,black,Vector3(0,0,0.037),Vector3(-PI*0.5,0,0))
    _piece(root,"Bezel",_ring(0.066,0.082),_casing(Color("#c9cdce"),0.6),Vector3.ZERO,Vector3(PI*0.5,0,0))
    _piece(root,"Bracket",_box(Vector3(0.035,0.09,0.02)),black,Vector3(0,-0.095,0.045),Vector3.ZERO)
    return root

## Case and bracket of the rear fog lamp; the origin is the glass centre, the glass faces +Z.
static func fog_rear_case() -> Node3D:
    var root := Node3D.new()
    root.name = "FogCaseRear"
    var black := _casing(Color("#1b1e20"),0.2)
    _piece(root,"Case",_box(Vector3(0.165,0.085,0.05)),black,Vector3(0,0,-0.028),Vector3.ZERO)
    _piece(root,"Bracket",_box(Vector3(0.05,0.07,0.02)),black,Vector3(0,0.07,-0.03),Vector3.ZERO)
    return root

## The look of a round headlamp: glass with `fluting()`, which also shapes its glow.
static func _flute(glass: StandardMaterial3D) -> void:
    glass.albedo_color = Color("#c9d0d2")
    glass.albedo_texture = fluting()
    flute_glow(glass)

## The colour goes into the picture, which is added to black. To multiply the two would be another shader.
static func flute_glow(glass: StandardMaterial3D) -> void:
    glass.emission_texture = fluting(glass.emission)
    glass.emission = Color.BLACK

## The body of a van, the stock one or an 8×8, has glass of its own for every lamp, and places for the picture on its
## headlamps. Call it after each lamp has got the material that lights up (`VehicleLamps`): that one takes the picture.
## The lamps of a parked 8×8 have none and never burn: here they get one that looks like the driven one's, with its shader.
static func flute_headlamps(skin: Node3D) -> void:
    for part: MeshInstance3D in skin.find_children("*","MeshInstance3D",true,false):
        for i in part.mesh.get_surface_count():
            var glass := part.get_active_material(i) as StandardMaterial3D
            if glass==null or glass.resource_name!="vanlamp_head":
                continue
            if part.get_surface_override_material(i)==null:
                glass = glass.duplicate()
                glass.cull_mode = BaseMaterial3D.CULL_BACK
                glass.emission_enabled = true
                glass.emission = Color("#fff9e8") # of `VehicleLamps`: the picture of the driven ones, not one more
                glass.emission_energy_multiplier = 0.0
                part.set_surface_override_material(i,glass)
            _flute(glass)

## The lamps on the rear bumper of the flatbed that its GLB lacks or cannot light: the reversing lamp, the red tail and
## stop lenses and the amber turn lenses, with their own materials. The van has all of its lamps in its body.
## Returns `[material, id]` pairs for `VehicleLamps.add_lens`; parked cars ignore them.
static func add_lenses(skin: Node3D, variant: int) -> Array:
    var pairs := []
    if variant!=1:
        return pairs
    var m := lamp_mounts(variant)
    var white := _glass(Color("#fff9e8"))
    white.albedo_color = Color("#d9d8cd")
    _piece(skin,"ReverseCase",_box(Vector3(0.12,0.075,0.02)),_casing(Color("#1b1e20"),0.2),m.reverse-Vector3(0,0,0.012),Vector3.ZERO)
    _piece(skin,"ReverseLens",_box(Vector3(0.10,0.055,0.022)),white,m.reverse,Vector3.ZERO)
    pairs.append([white,"reverse"])
    for mesh_node in skin.find_children("*","MeshInstance3D",true,false):
        var mesh := mesh_node as MeshInstance3D
        for i in mesh.mesh.get_surface_count():
            var mat := mesh.get_active_material(i)
            if mat!=null and mat.resource_name.begins_with("Tail lamp"):
                var red := _glass(Color("#ff2919"))
                mesh.set_surface_override_material(i,red)
                pairs.append([red,"rear"])
    # One horizontal block per side as on a real flatbed: amber outboard, red inboard.
    # Left is the driver's side (-X, the front is -Z).
    for side in [-1.0,1.0]:
        var amber := _glass(Color("#ff991c"))
        _piece(skin,"BlinkerLens"+("L" if side<0.0 else "R"),_box(Vector3(0.085,0.055,0.022)),amber,Vector3(side*0.855,m.tail[0].y,m.tail[0].z+0.001),Vector3.ZERO)
        pairs.append([amber,"blinker_l" if side<0.0 else "blinker_r"])
    return pairs

const GIFT_PALETTE := {"red":Color("#d8281f"),"green":Color("#1f8a3c"),"blue":Color("#2860c8"),"gold":Color("#e6b422"),"white":Color("#f2f2ec")}
const GIFT_COUNT := 9 # boxes in the full pile
## Wrapping colour for a box of each colour, so the ribbon always contrasts.
const GIFT_RIBBON := {"red":"gold","green":"red","blue":"white","gold":"red","white":"red"}

static func _gift_material(colour: String) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = GIFT_PALETTE[colour]
    material.roughness = 0.7
    return material

static func _gift_part(tool: SurfaceTool, size: Vector3, xform: Transform3D) -> void:
    var mesh := BoxMesh.new()
    mesh.size = size
    tool.append_from(mesh,0,xform)

## Decoration only (no collision): New Year gifts piled on the flatbed deck. `FlatbedDeck` spans
## x -1.05..1.05, z -0.45..2.17 with its top at y=1.119 in skin coordinates.
## The first `count` boxes of the pile, standing on `base_y`; the first three are one row on the floor.
static func gifts(count := GIFT_COUNT, base_y := 1.119) -> Node3D:
    var root := MeshInstance3D.new()
    root.name = "NewYearGifts"
    var tools := {}
    for colour: String in GIFT_PALETTE:
        var tool := SurfaceTool.new()
        tool.begin(Mesh.PRIMITIVE_TRIANGLES)
        tools[colour] = tool
    # [colour, centre x, centre z, size, layer base y offset]
    var layout := [
        ["red",-0.65,0.80,Vector3(0.55,0.32,0.50),0.0],
        ["green",0.0,0.80,Vector3(0.50,0.32,0.50),0.0],
        ["blue",0.65,0.80,Vector3(0.55,0.32,0.50),0.0],
        ["white",-0.40,1.45,Vector3(0.50,0.32,0.50),0.0],
        ["gold",0.40,1.45,Vector3(0.50,0.32,0.50),0.0],
        ["gold",-0.32,0.80,Vector3(0.45,0.28,0.40),0.32],
        ["white",0.33,0.80,Vector3(0.40,0.28,0.40),0.32],
        ["blue",0.0,1.45,Vector3(0.45,0.28,0.40),0.32],
        ["green",-0.32,0.80,Vector3(0.28,0.25,0.28),0.60]]
    var sizes: Array[Vector3] = []
    var index := 0
    for g: Array in layout.slice(0,count):
        var size: Vector3 = g[3]
        sizes.append(size)
        var colour: String = g[0]
        var ribbon: String = GIFT_RIBBON[colour]
        var at := Vector3(g[1],base_y+g[4]+size.y*0.5,g[2])
        var turn := Basis(Vector3.UP,(index%3-1)*0.12)
        var box := Transform3D(turn,at)
        var body: SurfaceTool = tools[colour]
        var wrap: SurfaceTool = tools[ribbon]
        _gift_part(body,size,box)
        _gift_part(wrap,Vector3(size.x+0.008,size.y+0.008,0.06),box)
        _gift_part(wrap,Vector3(0.06,size.y+0.008,size.z+0.008),box)
        var top := Vector3(0,size.y*0.5+0.02,0)
        _gift_part(wrap,Vector3(0.05,0.04,0.05),box*Transform3D(Basis.IDENTITY,top))
        _gift_part(wrap,Vector3(0.12,0.025,0.035),box*Transform3D(Basis(Vector3.BACK,0.6),top+Vector3(-0.05,0.02,0)))
        _gift_part(wrap,Vector3(0.12,0.025,0.035),box*Transform3D(Basis(Vector3.BACK,-0.6),top+Vector3(0.05,0.02,0)))
        index += 1
    # One surface (one draw call) per colour: five in all for the whole pile.
    var mesh := ArrayMesh.new()
    for colour: String in GIFT_PALETTE:
        var tool: SurfaceTool = tools[colour]
        var surface := mesh.get_surface_count()
        tool.commit(mesh)
        if mesh.get_surface_count()>surface: # a small pile may not have every colour
            mesh.surface_set_material(surface,_gift_material(colour))
    root.mesh = mesh
    root.set_meta("box_sizes",sizes)
    return root

## Leaves `count` boxes on the flatbed `skin`; with 0 the pile is hidden.
static func set_gift_count(skin: Node3D, count: int) -> void:
    var pile := skin.find_child("NewYearGifts",true,false) as MeshInstance3D
    pile.visible = count>0
    var fresh := gifts(count) as MeshInstance3D
    pile.mesh = fresh.mesh
    pile.set_meta("box_sizes",fresh.get_meta("box_sizes"))
    fresh.free()
