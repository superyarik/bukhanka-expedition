extends RefCounted
## The trees of 0.39.0: a trunk with three cones, or a pale trunk with two balls. --gfx-disable=forest
## draws them again; without the flag nothing of this file is built.

## The cone of a fir. The trunk and the ball of a birch are the terrain's own meshes for props.
static func cone() -> Mesh:
    var pine := CylinderMesh.new()
    pine.height = 1.0
    pine.top_radius = 0.035
    pine.bottom_radius = 0.50
    pine.radial_segments = 7
    pine.rings = 1
    return pine

## [mesh, transform, colour] of every piece of a tree of forest_visuals.gd.
static func parts(tree: Array) -> Array:
    var kind: StringName = tree[0]
    var p: Vector3 = tree[1]
    var h: float = tree[2]
    var yaw: float = tree[3]
    var tint: Color = tree[4]
    var pieces: Array = []
    if kind == &"fir":
        pieces.append(_part("trunk",p+Vector3.UP*h*0.18,Vector3(h*0.067,h*0.37,h*0.067),Color("#544331"),yaw))
        for i: int in range(3):
            var f := float(i)
            var width := h*(0.49-f*0.12)
            pieces.append(_part("pine",p+Vector3.UP*h*(0.46+f*0.19),Vector3(width,h*0.42,width),tint.lightened(f*0.075),yaw+f*0.35))
    else:
        pieces.append(_part("trunk",p+Vector3.UP*h*0.42,Vector3(h*0.060,h*0.85,h*0.060),Color("#d1c5a4"),yaw))
        for i: int in range(2):
            var f := float(i)
            var width := h*(0.41-f*0.14)
            pieces.append(_part("stone",p+crown_offset(h,i),Vector3(width,h*0.47,width),tree[4+i],yaw+f))
    return pieces

## Where a crown of a birch (0 the lower, 1 the upper) stands from the foot of the tree. The scatter
## of the terrain lists these places in every look.
static func crown_offset(height: float, layer: int) -> Vector3:
    var f := float(layer)
    return Vector3(-height*0.09+f*height*0.15,height*(0.73+f*0.16),height*0.035)

static func _part(mesh: String, at: Vector3, size: Vector3, colour: Color, yaw: float) -> Array:
    return [mesh,Transform3D(Basis(Vector3.UP,yaw).scaled_local(size),at),colour]
