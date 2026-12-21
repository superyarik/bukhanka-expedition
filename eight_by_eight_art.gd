extends RefCounted
## Model reference: the Bukhanka van and the Golovastik flatbed shells on the same balloon-tyred chassis.
## Local -Z is forward, and wheel instances are centered and rotate about X.

const VAN := preload("res://art/bukhanka_8x8_van.glb")
const CAB := preload("res://art/bukhanka_8x8_cab.glb")
const TYRE := preload("res://art/bukhanka_8x8_wheel.glb")

static func body(variant: int) -> Node3D:
    var skin := (CAB if variant==1 else VAN).instantiate() as Node3D
    if variant==1:
        skin.add_child(gifts(),true)
    return skin

## Where the wiper rig sits on a shell: the stock pair raised with the 0.3 m body offset, at the
## base of the windshield. Both GLBs already carry that pair; `WinterWeather.add_wipers` uses it
## as the fallback mount for a skin without one.
static func wiper_mount(_variant: int) -> Transform3D:
    return Transform3D(Basis.IDENTITY,Vector3(0,0.3,0))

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

## Lamp points in car coordinates, taken from the centres of the lens surfaces in the GLBs
## (`vanlamp_head*`, `vanlamp_tail`, `Tail lamp*`). Variant -1 is the stock van from `lab.gd`.
## `head` is a little ahead of the lens so the beam never starts inside the body.
static func lamp_mounts(variant: int) -> Dictionary:
    if variant<0:
        return {"head":[Vector3(-0.641,0.633,-2.066),Vector3(0.641,0.633,-2.066)] as Array[Vector3],
            "tail":[Vector3(-0.45,0.564,2.14),Vector3(0.45,0.564,2.14)] as Array[Vector3],
            "fog":[Vector3(-0.50,0.38,-2.17),Vector3(0.50,0.38,-2.17)] as Array[Vector3],
            "fog_rear":Vector3(-0.45,0.34,2.20),"tail_z":2.14}
    var head: Array[Vector3] = [Vector3(-0.641,0.932,-2.066),Vector3(0.641,0.932,-2.066)]
    var fog: Array[Vector3] = [Vector3(-0.50,0.56,-2.325),Vector3(0.50,0.56,-2.325)]
    if variant==1:
        # The flatbed has only the bumper lamps: red and white lenses on its rear bumper.
        return {"head":head,"tail":[Vector3(-0.75,0.55,2.296),Vector3(0.75,0.55,2.296)] as Array[Vector3],
            "fog":fog,"fog_rear":Vector3(-0.40,0.58,2.31),"tail_z":2.30}
    return {"head":head,"tail":[Vector3(-0.863,0.855,2.095),Vector3(0.863,0.855,2.095)] as Array[Vector3],
        "fog":fog,"fog_rear":Vector3(-0.40,0.58,2.31),"tail_z":2.12}

## Hover kit for `CyberFlight.configure`, in car coordinates. Variant -1 is the stock van with
## the original flight values. `pods`: the four engines. `sweep`: the clearance box cast before
## every move, centred 0.93 m above the axle line. `tuck_side`/`tuck_lift`: how far each wheel
## moves inwards and up as it folds. `footprint`: half-extents of the rectangle sampled under
## the wheels before touchdown.
static func flight_profile(variant: int) -> Dictionary:
    if variant<0:
        return {"pods":[Vector3(-0.73,0.03,-1.13),Vector3(-0.73,0.03,1.13),Vector3(0.73,0.03,-1.13),Vector3(0.73,0.03,1.13)] as Array[Vector3],
            "spills":[0,1,2,3] as Array[int],
            "sweep":Vector3(1.75,1.48,4.0),"tuck_side":0.32,"tuck_lift":0.52,"footprint":Vector2(0.73,1.15)}
    # Both bodies share the chassis. One engine sits in the arch of every wheel (x ±0.98, axles
    # at z ±1.69 and ±0.64), raised to the frame, ordered left then right per axle from the front.
    # Only the outer axles (pods 0, 1, 6, 7) carry a ground light: the car already lights two
    # headlight beams and the tail pool, and an object takes at most 8 lights. The sweep follows
    # the physics hull from `lab._make_eight_hull` (1.94 m wide, y 0.04..1.89, 4.37 m long). The
    # 0.49 m balloon tyres fold further in and up than the stock ones, so they end up inside the body.
    var pods: Array[Vector3] = []
    for z in [-1.69,-0.64,0.64,1.69]:
        pods.append(Vector3(-1.0,0.06,z))
        pods.append(Vector3(1.0,0.06,z))
    return {"pods":pods,"spills":[0,1,6,7] as Array[int],
        "sweep":Vector3(1.86,1.74,4.24),"tuck_side":0.46,"tuck_lift":0.58,"footprint":Vector2(0.98,1.69)}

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

## Lenses the GLBs lack, as separate meshes with their own materials: bright discs over the
## dull front glass of both bodies, and red stop plus white reversing lenses on the flatbed's
## rear bumper. Returns `[material, id]` pairs for `VehicleLamps.add_lens`.
static func add_lenses(skin: Node3D, variant: int) -> Array:
    var pairs := []
    var m := lamp_mounts(variant)
    for p: Vector3 in m.head:
        var disc := CylinderMesh.new()
        disc.top_radius = 0.095
        disc.bottom_radius = 0.095
        disc.height = 0.012
        disc.radial_segments = 28
        disc.rings = 1
        var glass := _glass(Color("#fff9e8"))
        _piece(skin,"HeadLensDisc",disc,glass,Vector3(p.x,p.y,-2.057),Vector3(PI*0.5,0,0))
        pairs.append([glass,"head"])
    if variant==1:
        for mesh_node in skin.find_children("*","MeshInstance3D",true,false):
            var mesh := mesh_node as MeshInstance3D
            for i in mesh.mesh.get_surface_count():
                var mat := mesh.get_active_material(i)
                if mat!=null and mat.resource_name.begins_with("Tail lamp"):
                    var red := _glass(Color("#ff2919"))
                    mesh.set_surface_override_material(i,red)
                    pairs.append([red,"tail"])
        for p: Vector3 in m.tail:
            var white_pos := Vector3(p.x*0.8,p.y,p.z+0.001)
            var box := BoxMesh.new()
            box.size = Vector3(0.10,0.055,0.022)
            var white := _glass(Color("#fff9e8"))
            _piece(skin,"ReverseLens",box,white,white_pos,Vector3.ZERO)
            pairs.append([white,"reverse"])
        # Turn signals beside the bumper lamps: left is the driver's side (-X, the front is -Z).
        for side in [-1.0,1.0]:
            var amber := _glass(Color("#ff991c"))
            var tab := BoxMesh.new()
            tab.size = Vector3(0.10,0.055,0.022)
            _piece(skin,"BlinkerLens"+("L" if side<0.0 else "R"),tab,amber,Vector3(side*0.93,m.tail[0].y,m.tail[0].z+0.001),Vector3.ZERO)
            pairs.append([amber,"blinker_l" if side<0.0 else "blinker_r"])
    return pairs

const GIFT_PALETTE := {"red":Color("#d8281f"),"green":Color("#1f8a3c"),"blue":Color("#2860c8"),"gold":Color("#e6b422"),"white":Color("#f2f2ec")}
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
static func gifts() -> Node3D:
    var root := MeshInstance3D.new()
    root.name = "NewYearGifts"
    var tools := {}
    for colour: String in GIFT_PALETTE:
        var tool := SurfaceTool.new()
        tool.begin(Mesh.PRIMITIVE_TRIANGLES)
        tools[colour] = tool
    var deck_top := 1.119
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
    for g: Array in layout:
        var size: Vector3 = g[3]
        sizes.append(size)
        var colour: String = g[0]
        var ribbon: String = GIFT_RIBBON[colour]
        var at := Vector3(g[1],deck_top+g[4]+size.y*0.5,g[2])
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
        tool.commit(mesh)
        mesh.surface_set_material(mesh.get_surface_count()-1,_gift_material(colour))
    root.mesh = mesh
    root.set_meta("box_sizes",sizes)
    return root
