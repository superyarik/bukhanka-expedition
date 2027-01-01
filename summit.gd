extends Node3D
## The big rock over the mountain hangar with the road to its top: what stands in the world of the baked shape
## (summit_layout.gd). The ground material, the snow and the tracks come by the meta of the bodies, as for the land.
const L = preload("res://summit_layout.gd")

func build(course: Node3D) -> void:
    var ground := _body(course,"SummitRoad",L.ROCK.faces.slice(0,L.ROCK.road_corners),["Dirt"])
    ground.set_meta("winter_ground",true)
    _body(course,"SummitRock",L.ROCK.faces.slice(L.ROCK.road_corners)+L.ROCK.loose_faces,["SceneryCollision","Rock"])
    for arrays: Array in L.ROCK.chunks:
        var mesh := ArrayMesh.new()
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
        mesh.surface_set_material(0,course.ground_material())
        var part := MeshInstance3D.new()
        part.mesh = mesh
        ground.add_child(part)

## A child of the course itself: there the winter and the ground material look for the ground.
func _body(course: Node3D,title: String,faces: PackedVector3Array,groups: Array) -> StaticBody3D:
    var body := StaticBody3D.new()
    body.name = title
    for group: String in groups: body.add_to_group(group)
    course.add_child(body)
    var shape := ConcavePolygonShape3D.new()
    shape.backface_collision = true
    shape.set_faces(faces)
    var hull := CollisionShape3D.new()
    hull.shape = shape
    body.add_child(hull)
    return body
