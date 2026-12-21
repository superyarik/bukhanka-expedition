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
            "fog_rear":Vector3(0.45,0.34,2.20),"tail_z":2.14}
    var head: Array[Vector3] = [Vector3(-0.641,0.932,-2.066),Vector3(0.641,0.932,-2.066)]
    var fog: Array[Vector3] = [Vector3(-0.50,0.56,-2.325),Vector3(0.50,0.56,-2.325)]
    if variant==1:
        # The flatbed has only the bumper lamps: red and white lenses on its rear bumper.
        return {"head":head,"tail":[Vector3(-0.75,0.55,2.296),Vector3(0.75,0.55,2.296)] as Array[Vector3],
            "fog":fog,"fog_rear":Vector3(0.40,0.58,2.31),"tail_z":2.30}
    return {"head":head,"tail":[Vector3(-0.863,0.855,2.095),Vector3(0.863,0.855,2.095)] as Array[Vector3],
        "fog":fog,"fog_rear":Vector3(0.40,0.58,2.31),"tail_z":2.12}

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
    return pairs

const GIFT_PALETTE := {"red":Color("#d8281f"),"green":Color("#1f8a3c"),"blue":Color("#2860c8"),"gold":Color("#e6b422"),"white":Color("#f2f2ec")}
## Wrapping colour for a box of each colour, so the ribbon always contrasts.
const GIFT_RIBBON := {"red":"gold","green":"red","blue":"white","gold":"red","white":"red"}

static func _gift_material(colour: String, cache: Dictionary) -> StandardMaterial3D:
    if not cache.has(colour):
        var material := StandardMaterial3D.new()
        material.albedo_color = GIFT_PALETTE[colour]
        material.roughness = 0.7
        cache[colour] = material
    return cache[colour]

static func _gift_part(parent: Node3D, label: String, size: Vector3, material: StandardMaterial3D, p: Vector3, tilt := Vector3.ZERO) -> void:
    var mesh := BoxMesh.new()
    mesh.size = size
    mesh.material = material
    var node := MeshInstance3D.new()
    node.name = label
    node.mesh = mesh
    node.position = p
    node.rotation = tilt
    parent.add_child(node,true)

## Decoration only (no collision): New Year gifts piled on the flatbed deck. `FlatbedDeck` spans
## x -1.05..1.05, z -0.45..2.17 with its top at y=1.119 in skin coordinates.
static func gifts() -> Node3D:
    var root := Node3D.new()
    root.name = "NewYearGifts"
    var cache := {}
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
    var index := 0
    for g: Array in layout:
        var size: Vector3 = g[3]
        var box := Node3D.new()
        box.name = "Gift%d" % index
        box.position = Vector3(g[1],deck_top+g[4]+size.y*0.5,g[2])
        box.rotation.y = (index%3-1)*0.12
        root.add_child(box,true)
        var colour: String = g[0]
        var ribbon := _gift_material(GIFT_RIBBON[colour],cache)
        _gift_part(box,"Body",size,_gift_material(colour,cache),Vector3.ZERO)
        _gift_part(box,"RibbonX",Vector3(size.x+0.008,size.y+0.008,0.06),ribbon,Vector3.ZERO)
        _gift_part(box,"RibbonZ",Vector3(0.06,size.y+0.008,size.z+0.008),ribbon,Vector3.ZERO)
        var top := Vector3(0,size.y*0.5+0.02,0)
        _gift_part(box,"BowKnot",Vector3(0.05,0.04,0.05),ribbon,top)
        _gift_part(box,"BowLeft",Vector3(0.12,0.025,0.035),ribbon,top+Vector3(-0.05,0.02,0),Vector3(0,0,0.6))
        _gift_part(box,"BowRight",Vector3(0.12,0.025,0.035),ribbon,top+Vector3(0.05,0.02,0),Vector3(0,0,-0.6))
        index += 1
    return root
