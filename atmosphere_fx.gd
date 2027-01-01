extends Node3D
## Low haze over the water and in the hollows. On every profile it is the engine's own height fog: no layer, no
## shader and no draw call. The height term of GL Compatibility asks only how deep a place lies under
## fog_height, in world metres, not how far away it is, and the sky does not read it. The map lies between
## -30 and +45 m, so one level for all of it cannot be: the level is that of the low place that the camera
## is near, and elsewhere the haze is zero, which the engine's shader skips.
## Only fog_height and fog_height_density are written here. The density and the colour of the fog stay with
## day_night.gd. A PC (HAZE_LAYERS) also gets soft patches that drift over these places, one draw call while
## the camera is near one of them. --gfx-disable=haze: there is no such node.
const GraphicsProfile = preload("res://graphics_profile.gd")
const Terrain = preload("res://expedition_terrain.gd")
const LAYER := "res://haze_layer.gdshader" # loaded when needed: a phone never builds it

## `at`: the middle, on the water or on the mud. `top`: metres of haze above it, low enough for the road to
## come out of it at the bank: the engine veils what is near as much as what is far, and a level over the
## whole road would only wash the picture out. `reach`: metres from the camera to the middle at which the
## haze begins to gather; it is all there at half of them. `half`: half the size of its patches of a PC.
const PLACES := {
    &"mill":{"at":Vector3(-4.0,-0.305,239.0),"top":0.75,"reach":150.0,"half":Vector2(52,27)},
    &"stone":{"at":Vector3(468.0,2.844,65.0),"top":0.85,"reach":160.0,"half":Vector2(82,27)},
    &"pond":{"at":Vector3(-126.0,-0.735,-339.0),"top":0.75,"reach":150.0,"half":Vector2(64,45)},
    &"clay":{"at":Vector3(228.0,15.29,-199.0),"top":0.35,"reach":110.0,"half":Vector2(21,24)},
}
const DENSITY := 0.65   # for each metre of depth, at the height of the passage between night and day
const NIGHT := 0.40     # the share of it at night
const DAY := 0.18       # and by day
const SNOWED := 0.5     # from this much of a blizzard on there is none
const UNDER_EYE := 0.5  # metres: the haze stays below the eye, so that the cabin is never full of it
const GATHER := 3.0     # shares a second: it is there before the passage is over
const THIN := 1.0/60.0  # and thins out within a minute after it, so that one can still drive into it
const DOOR := 1.2       # shares a second, on the way under a roof and out again
# The patches of a PC. Metres over `at`, and the share of each sheet: many faint ones, so that a wall that
# stands in the haze shows no step where they cut it.
const SHEETS := [Vector2(0.3,1.0),Vector2(0.6,0.85),Vector2(0.95,0.6),Vector2(1.35,0.35)]
const GRID := 4.0              # metres between the points that know the ground under them
const THICK := 0.15            # of one sheet, looked at from above, at the height of the passage
const PALER := 0.35            # the lit haze of the day is paler than the fog far away

var env: Environment
var level := DAY        # what lies now, 0..1
var outdoors := 1.0     # 0 under the vault
var layers := {}        # id -> MeshInstance3D, on a PC; its mesh is built when the camera first comes near
var mist: ShaderMaterial # of them all
var van: Node3D         # the patches part round the van and its trailer
var rig: Node3D         # trailer_rig.gd
var _density := 0.0     # as written last: the Environment keeps 32 bits and would never be equal
var _height := 0.0

static func wanted(profile: Dictionary) -> bool:
    return profile.haze>GraphicsProfile.HAZE_NONE and not GraphicsProfile.disabled("haze")

func setup(world: Environment) -> void:
    env = world

## The layers of the profile. Call it again with another one: nothing of the former stays.
func apply_profile(profile: Dictionary,van_body: Node3D,trailer_rig: Node3D) -> void:
    van = van_body
    rig = trailer_rig
    for node in get_children():
        remove_child(node)
        node.free()
    layers.clear()
    mist = null
    set_process(false)
    if profile.haze<GraphicsProfile.HAZE_LAYERS:
        return
    mist = ShaderMaterial.new()
    mist.shader = load(LAYER)
    mist.render_priority = -1 # before the glass of the van and the spray, as the water
    for id: StringName in PLACES:
        var node := MeshInstance3D.new()
        node.name = "Haze_"+id
        node.position = PLACES[id].at
        node.material_override = mist
        node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        node.sorting_offset = 1000.0 # but after the water
        node.visible = false
        add_child(node)
        layers[id] = node

## The share of the haze for a night of 0..1 (after the interpolation of day_night.gd).
static func share_of(night: float) -> float:
    return maxf(lerpf(DAY,NIGHT,night),smoothstep(0.0,1.0,4.0*night*(1.0-night)))

## Each physics tick, after day_night.gd has painted: `night` and `snow` are its values after the interpolation.
func update_weather(night: float,snow: float,camera_pos: Vector3,indoors: bool) -> void:
    var dt := get_physics_process_delta_time()
    var share := share_of(night)
    level = move_toward(level,share,dt*(GATHER if share>level else THIN))
    outdoors = move_toward(outdoors,0.0 if indoors else 1.0,dt*DOOR)
    var amount := 0.0
    var here := &""
    var height := _height
    for id: StringName in PLACES:
        var place: Dictionary = PLACES[id]
        var away: float = camera_pos.distance_to(place.at)
        if away<place.reach: # no two of them reach the same spot
            here = id
            amount = level*outdoors*(1.0-smoothstep(0.0,SNOWED,snow))*(1.0-smoothstep(0.5,1.0,away/place.reach))
            height = minf(place.at.y+place.top,camera_pos.y-UNDER_EYE)
            break
    # In steps too small to be seen, so that a slow change does not write on every tick.
    var density := snappedf(DENSITY*amount,0.001)
    if density!=_density:
        _density = density
        env.fog_height_density = density
    height = snappedf(height,0.01)
    if density>0.0 and height!=_height:
        _height = height
        env.fog_height = height
    if mist!=null:
        _drift(here,amount,night)

func _drift(here: StringName,amount: float,night: float) -> void:
    var seen := false
    for id: StringName in layers:
        layers[id].visible = id==here and amount>0.02
        seen = seen or layers[id].visible
    set_process(seen)
    if not seen:
        return
    if layers[here].mesh==null:
        layers[here].mesh = _sheets(PLACES[here])
    mist.set_shader_parameter(&"thick",THICK*amount)
    mist.set_shader_parameter(&"tint",env.fog_light_color.lerp(Color.WHITE,PALER*(1.0-night)))

func _process(_dt: float) -> void:
    if not is_instance_valid(van):
        return
    var at := van.global_position
    mist.set_shader_parameter(&"van",at)
    mist.set_shader_parameter(&"tow",rig.attached.global_position if is_instance_valid(rig) and is_instance_valid(rig.attached) else at)

## A few flat sheets in one mesh. UV.x: the share of the sheet, 0 at the rim. UV.y: metres over the ground or the water.
static func _sheets(place: Dictionary) -> ArrayMesh:
    var at: Vector3 = place.at
    var half: Vector2 = place.half
    var size := Vector2i((half*2.0/GRID).ceil())
    var spots := PackedVector3Array() # x and z from the middle; y the ground over `at`
    var rims := PackedFloat32Array()
    for j in size.y+1:
        for i in size.x+1:
            var p := Vector2(i,j)/Vector2(size)*2.0-Vector2.ONE
            var round_off := pow(pow(p.x,4.0)+pow(p.y,4.0),0.25)
            p *= half
            spots.append(Vector3(p.x,maxf(Terrain.sample(at.x+p.x,at.z+p.y)-at.y,0.0),p.y))
            rims.append(1.0-smoothstep(0.55,1.0,round_off))
    var vertices := PackedVector3Array()
    var uvs := PackedVector2Array()
    var indices := PackedInt32Array()
    for sheet: Vector2 in SHEETS:
        var first := vertices.size()
        for i in spots.size():
            vertices.append(Vector3(spots[i].x,sheet.x,spots[i].z))
            uvs.append(Vector2(rims[i]*sheet.y,sheet.x-spots[i].y))
        for j in size.y:
            for i in size.x:
                var a := first+j*(size.x+1)+i
                var b := a+size.x+1
                # Nothing of it shows where it lies in the ground or beyond the rim.
                if maxf(maxf(uvs[a].y,uvs[a+1].y),maxf(uvs[b].y,uvs[b+1].y))>0.0 and maxf(maxf(uvs[a].x,uvs[a+1].x),maxf(uvs[b].x,uvs[b+1].x))>0.0:
                    indices.append_array([a,a+1,b,a+1,b+1,b])
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return mesh
