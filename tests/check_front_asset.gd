extends SceneTree

var count := 0
var glass := false

func scan(n: Node) -> void:
    if n is MeshInstance3D:
        var mesh: Mesh = n.mesh
        if mesh:
            count += mesh.get_surface_count()
            for i in mesh.get_surface_count():
                var mat: Material = mesh.surface_get_material(i)
                if mat is BaseMaterial3D and ("transparent" in mat.resource_name or mat.resource_name.begins_with("Clear glazing")):
                    glass = mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_color.a < 0.6
    for child in n.get_children():
        scan(child)

func _initialize() -> void:
    var scene := load("res://art/bukhanka_body.glb") as PackedScene
    if not scene:
        quit(1)
        return
    var art: Node = scene.instantiate()
    scan(art)
    art.free()
    var wheel_ok: bool = load("res://art/bukhanka_wheel.glb") is PackedScene
    print("FRONT asset surfaces=",count," transparent_windshield=",glass," rotating_wheel_scene=",wheel_ok)
    quit(0 if count >= 20 and glass and wheel_ok else 1)
