extends Node
const COATING = preload("res://van_grime.gdshader")
const Paint := ["olive","olive trim","roof olive","mud flap","bumper"]
const Tires := ["rubber","rim","steel dark","rubber side","tread"]
var van: Vehicle
var level := 0.0
var coat := ShaderMaterial.new()
var coated_surfaces := 0
var glass_surfaces := 0
var installed := {}
var paint_passes: Array[StandardMaterial3D] = []
var dripping := false
var last_grime := -1.0
var skin: Node3D
var skin_rest := Transform3D.IDENTITY

## The mud frame is read in _process, after every script that moves the van in this frame.
const LAST := 1000000

func _ready() -> void:
    process_priority = LAST

func setup(car: Vehicle, body: Node3D, door: Node3D) -> void:
    van = car
    coat.shader = COATING
    _install_tree(body,Paint)
    _install_tree(door,Paint)
    for wheel: Wheel in car.wheel_array:
        _install_tree(wheel,Tires)
    follow(body)

## The mud pattern is drawn in the frame of this body skin. In flight the skin banks and pitches
## while the physics body stays level, so the pattern must turn with the skin, not with the body.
## Call it on the ground, when the skin is in its rest pose.
func follow(body: Node3D) -> void:
    skin = body
    if is_instance_valid(skin) and is_instance_valid(van):
        skin_rest = van.global_transform.affine_inverse()*skin.global_transform
    sync()

func add_gear(root: Node3D) -> void:
    _install_tree(root,["fleet_gear","rubber","rim","steel dark","rubber side","tread"])
    sync()

func add_eight_by_eight(root: Node3D) -> void:
    _install_tree(root,["Bukhanka cab sage","Bukhanka van slate","Enamel shadow","Low pressure tyre","Tyre tread","rim","bumper"])
    sync()

func _install_tree(parent: Node3D, picked: Array) -> void:
    if not is_instance_valid(parent):
        return
    if parent is MeshInstance3D:
        _install_mesh(parent,picked)
    for child in parent.find_children("*","MeshInstance3D",true,false):
        _install_mesh(child,picked)

func _install_mesh(instance: MeshInstance3D, picked: Array) -> void:
    if not instance.mesh or installed.has(instance):
        return
    installed[instance] = true
    var full := instance.material_override as StandardMaterial3D
    if full != null and picked.has(full.resource_name):
        var pair := full.duplicate() as StandardMaterial3D
        pair.next_pass = coat if dripping else null
        instance.material_override = pair
        paint_passes.append(pair)
        coated_surfaces += 1
        return
    for i in instance.mesh.get_surface_count():
        var material := instance.get_active_material(i) as StandardMaterial3D
        if not material:
            continue
        if material.resource_name.begins_with("Clear glazing"):
            glass_surfaces += 1
        if material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or not picked.has(material.resource_name):
            continue
        var paired := material.duplicate() as StandardMaterial3D
        paired.next_pass = coat if dripping else null
        paint_passes.append(paired)
        instance.set_surface_override_material(i,paired)
        coated_surfaces += 1

func set_grime(value: float) -> void:
    level = clampf(value,0.0,1.0)
    sync()

func sync() -> void:
    var needs_pass := level>=0.003
    if needs_pass != dripping:
        # Keep the second draw pass completely off while the van is clean.
        for material: StandardMaterial3D in paint_passes:
            material.next_pass = coat if needs_pass else null
        dripping = needs_pass
    if not is_equal_approx(last_grime,level):
        coat.set_shader_parameter("grime",level)
        last_grime=level
    place()

func _process(_dt: float) -> void:
    place()

## Hands the shader the frame of the body skin as it will be drawn. Read it once per drawn frame,
## after the last physics tick, never inside the tick: flight moves the van late in the tick, and a
## frame read before that leaves the pattern behind by speed/120 m, so it crawls as the speed changes.
func place() -> void:
    if level<=0.0 or not is_instance_valid(van):
        return
    var frame := van.get_global_transform_interpolated()
    if is_instance_valid(skin):
        frame = skin.get_global_transform_interpolated()*skin_rest.affine_inverse()
    coat.set_shader_parameter("van_from_world",frame.affine_inverse())
