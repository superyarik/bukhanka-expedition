extends SceneTree
## Writes tests/fixtures/gfx_ground.json, the reference for tests/gfx_ground.gd. Not a test: run it
## by hand, on a copy of the commit whose ground is the reference (the first one: 1f77cbb, 0.39.0).
## The test only reads the file. An existing reference is replaced only with -- --overwrite.
const Terrain = preload("res://expedition_terrain.gd")
const PATH := "res://tests/fixtures/gfx_ground.json"

## Five places of each zone of tools/perf/graphics_views.json: the middle, the edges and outside.
const PLACES := {
    "B": [Vector2(-344,550), Vector2(-343.2,545), Vector2(-338.1,558), Vector2(-349,556), Vector2(-328,550)],
    "C": [Vector2(228,-199), Vector2(238,-199), Vector2(228,-185), Vector2(253,-196), Vector2(203,-199)],
    "D": [Vector2(-6.2,238.9), Vector2(-2.6,238.9), Vector2(-6.2,242.4), Vector2(-6.2,233.6), Vector2(-6.2,256)],
    "E": [Vector2(468,65), Vector2(468,72), Vector2(468,56), Vector2(500,66), Vector2(468,100)],
    "I": [Vector2(-418,430), Vector2(-338,430), Vector2(-418,488), Vector2(-418,530), Vector2(-290,430)],
    "start": [Vector2(8,-23), Vector2(0,0), Vector2(8,-5)],
}

func _initialize() -> void:
    if FileAccess.file_exists(PATH) and "--overwrite" not in OS.get_cmdline_user_args():
        print("%s exists and is left as it is; -- --overwrite replaces it" % PATH)
        quit(1)
        return
    var places := PLACES.duplicate(true)
    # Both sides of the seams: between the strips, between the chunks and between the strips and the outer ground.
    var seams: Array = []
    for z: float in [100.0,170.0,238.9]:
        for off: float in [-87.0,-3.1,3.1,87.0]:
            for side: float in [-0.01,0.01]:
                seams.append(Vector2(Terrain.center_x(z)+off+side,z))
    for z: float in [-28.0,114.0,247.0,417.0]:
        for side: float in [-0.01,0.01]:
            seams.append(Vector2(Terrain.center_x(z),z+side))
    places["seam"] = seams
    var course := Terrain.new()
    var ground := RefCounted.new()
    ground.set_meta("expedition_terrain_surface",true)
    var points: Array = []
    for zone: String in places:
        for p: Vector2 in places[zone]:
            var y := Terrain.sample(p.x,p.y)
            var water: float = course.water_y_at_contact(Vector3(p.x,y,p.y))
            var colour: Color = Terrain._ground_color(p.x,p.y)
            points.append({"zone":zone,"x":p.x,"z":p.y,"height":y,
                "surface":course.tire_surface(Vector3(p.x,y,p.y),ground,"base"),
                "water":water if is_finite(water) else null,"color":[colour.r,colour.g,colour.b]})
    course.free()
    DirAccess.make_dir_recursive_absolute(PATH.get_base_dir())
    var lines := points.map(func(point: Dictionary) -> String: return JSON.stringify(point,"",false,true))
    FileAccess.open(PATH,FileAccess.WRITE).store_string("[\n"+",\n".join(lines)+"\n]\n")
    print("WROTE %d points" % points.size())
    quit()
