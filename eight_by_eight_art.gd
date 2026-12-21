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
