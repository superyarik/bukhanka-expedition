extends RefCounted
## Model reference: the Bukhanka van and the Golovastik flatbed shells on the same balloon-tyred chassis.
## Local -Z is forward, and wheel instances are centered and rotate about X.

const VAN := preload("res://art/bukhanka_8x8_van.glb")
const CAB := preload("res://art/bukhanka_8x8_cab.glb")
const TYRE := preload("res://art/bukhanka_8x8_wheel.glb")

static func body(variant: int) -> Node3D:
    return (CAB if variant==1 else VAN).instantiate() as Node3D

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
