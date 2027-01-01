"""Run from the editable bukhanka-cabin.blend, not from an imported GLB.
blender -b bukhanka-cabin.blend --python split_stock_wipers.py -- /path/to/project/art/tools/old_van
"""
import math
from pathlib import Path
import sys

import bpy
from mathutils import Matrix

OUT = Path(sys.argv[sys.argv.index("--") + 1])
scene = bpy.context.scene
source = next(c for c in scene.collection.children if c.name.startswith("01"))
names = ("Поводок нижнего дворника", "Щётка дворника")
parts = {name + suffix for name in names for suffix in ("", ".001")}
assert parts <= {obj.name for obj in source.objects}
collection = bpy.data.collections.new("Godot export")
scene.collection.children.link(collection)
depsgraph = bpy.context.evaluated_depsgraph_get()

def evaluated_copy(obj, destination):
    mesh = bpy.data.meshes.new_from_object(
        obj.evaluated_get(depsgraph), preserve_all_data_layers=True, depsgraph=depsgraph
    )
    mesh.transform(obj.matrix_world)
    copy = bpy.data.objects.new(obj.name + " export", mesh)
    destination.objects.link(copy)
    return copy

def select(objects):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]

def export(filename, objects):
    select(objects)
    # Godot import paths stay fixed; no render studio, door or wheel geometry included.
    bpy.ops.export_scene.gltf(
        filepath=str(OUT / filename), export_format="GLB",
        use_selection=True, export_yup=True, export_cameras=False, export_lights=False,
        export_animations=False,
    )

body = [evaluated_copy(obj, collection) for obj in source.objects
        if obj.type in {"MESH", "CURVE"} and obj.name not in parts]
select(body)
bpy.ops.object.join()
shell = bpy.context.object
shell.name = "Bukhanka_Body"
shell.data.name = shell.name
export("bukhanka_body.glb", [shell])

rigged = []
for suffix, name in (("", "StockWiperLeft"), (".001", "StockWiperRight")):
    arm = bpy.data.objects[names[0] + suffix]
    spindle = arm.matrix_world @ arm.data.splines[0].points[0].co.to_3d()
    pivot = bpy.data.objects.new(name, None)
    collection.objects.link(pivot)
    pivot.matrix_world = Matrix.Translation(spindle) @ Matrix.Rotation(math.atan(0.49), 4, "X")
    bpy.context.view_layer.update()
    pieces = [evaluated_copy(bpy.data.objects[part+suffix], collection) for part in names]
    select(pieces)
    bpy.ops.object.join()
    wiper = bpy.context.object
    wiper.name = name + "Geometry"
    wiper.data.name = wiper.name
    wiper.data.transform(pivot.matrix_world.inverted())
    wiper.parent = pivot
    wiper.matrix_parent_inverse = Matrix.Identity(4)
    wiper.matrix_basis = Matrix.Identity(4)
    rigged.extend([pivot,wiper])
export("bukhanka_stock_wipers.glb", rigged)
