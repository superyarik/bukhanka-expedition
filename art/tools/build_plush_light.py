"""The light shark for the bus passengers: up to 2,000 triangles, one surface, the colours of the four
materials baked into vertex colours. The pivot, the size and the orientation are those of plush_shark.glb.
Usage: /Applications/Blender.app/Contents/MacOS/Blender -b -P art/tools/build_plush_light.py"""
from pathlib import Path

import bpy

ART = Path(__file__).resolve().parents[1]
BUDGET = 2000
# Triangles left for a part, by its size in the full model. The first shares go to what makes the outline.
LEFT = {13440: 1080, 2304: 136, 624: 110, 48: 24, 24: 12}
EYE, GLINT = 56, 16
COLOR = "Color"


def only(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def left(obj):
    names = {obj.data.materials[face.material_index].name for face in obj.data.polygons}
    if names == {"Embroidery cream"}:
        return GLINT
    if names == {"Embroidery navy"} and len(obj.data.polygons) == 624:
        return EYE
    return LEFT[len(obj.data.polygons)]


def srgb(value):
    return value * 12.92 if value <= 0.0031308 else 1.055 * value ** (1 / 2.4) - 0.055


def paint(obj):
    """Base colours on the corners of the faces: a seam between two colours stays sharp. They are sRGB, not
    linear as glTF asks: the game's Compatibility renderer takes vertex colours as they are, and the material
    in bus_sharks.gd says `vertex_color_is_srgb`."""
    mesh = obj.data
    bases = [m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value for m in mesh.materials]
    colors = [(*map(srgb, base[:3]), 1.0) for base in bases]
    layer = mesh.color_attributes.new(COLOR, "FLOAT_COLOR", "CORNER")
    for face in mesh.polygons:
        for corner in face.loop_indices:
            layer.data[corner].color = colors[face.material_index]


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(ART / "plush_shark.glb"))
shark = next(obj for obj in bpy.data.objects if obj.type == "MESH")
only(shark)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=1e-5)
bpy.ops.mesh.separate(type="LOOSE")
bpy.ops.object.mode_set(mode="OBJECT")

parts = [obj for obj in bpy.data.objects if obj.type == "MESH"]
for part in parts:
    only(part)
    thinner = part.modifiers.new("Thinner", "DECIMATE")
    thinner.ratio = left(part) / len(part.data.polygons)
    thinner.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=thinner.name)
    paint(part)

bpy.ops.object.select_all(action="SELECT")
bpy.context.view_layer.objects.active = shark
bpy.ops.object.join()
shark.name = shark.data.name = "Plush_Shark_Light"
mesh = shark.data
for layer in list(mesh.uv_layers):
    mesh.uv_layers.remove(layer)
if "custom_normal" in mesh.attributes:
    mesh.attributes.remove(mesh.attributes["custom_normal"])
mesh.shade_smooth()
coat = bpy.data.materials.new("Plush coat")
coat.use_backface_culling = False
shader = coat.node_tree.nodes["Principled BSDF"]
shader.inputs["Roughness"].default_value = 0.94
shader.inputs["Metallic"].default_value = 0.0
colors = coat.node_tree.nodes.new("ShaderNodeVertexColor")
colors.layer_name = COLOR
coat.node_tree.links.new(colors.outputs["Color"], shader.inputs["Base Color"])
mesh.materials.clear()
mesh.materials.append(coat)
for face in mesh.polygons:
    face.material_index = 0
mesh.color_attributes.active_color_name = COLOR

triangles = sum(len(face.vertices) - 2 for face in mesh.polygons)
assert triangles <= BUDGET, triangles
bpy.ops.export_scene.gltf(filepath=str(ART / "plush_shark_light.glb"), export_format="GLB", use_selection=True,
                          export_yup=True, export_animations=False, export_vertex_color="MATERIAL")
print(f"plush_shark_light.glb: {triangles} triangles")
