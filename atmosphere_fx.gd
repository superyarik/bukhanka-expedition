extends Node3D
## Low haze over the water and in the hollows.
## At the mill it is the engine's own height fog, on every profile: no layer, no shader and no draw call. The
## height term of GL Compatibility asks only how deep a place lies under fog_height, in world metres: not how
## far away it is, and without a limit. So it serves only where no ground in sight lies far below the water.
## That is the mill alone: beside the pond and the stone ford the land falls by ten metres and more, and the
## fog would stand there as a wall. In flight the camera sees further, down to the town in its valley: none then.
## Away from the mill and by day its density is zero too, which the engine skips.
## Only fog_height and fog_height_density are written here. The density and the colour of the fog stay with
## day_night.gd. A PC (HAZE_LAYERS) also gets soft patches that drift over four low places, one draw call
## while the camera is near one of them. --gfx-disable=haze: there is no such node.
const GraphicsProfile = preload("res://graphics_profile.gd")
const Terrain = preload("res://expedition_terrain.gd")
const LAYER := "res://haze_layer.gdshader" # loaded when needed: a phone never builds it

## `at`: the middle, x and z; the terrain knows how high the water or the mud lies there. `reach`: metres from
## the camera to the middle at which the haze begins to gather; it is all there at half of them; no two places
## reach the same spot. `half`: half the size of the patch. `share`: of its strength.
const PLACES := {
    &"mill":{"at":Vector2(-4,239),"reach":150.0,"half":Vector2(52,27),"share":1.0},
    &"stone":{"at":Vector2(468,65),"reach":160.0,"half":Vector2(82,27),"share":1.0},
    &"pond":{"at":Vector2(-126,-339),"reach":150.0,"half":Vector2(64,45),"share":1.0},
    &"clay":{"at":Vector2(228,-199),"reach":110.0,"half":Vector2(21,24),"share":0.5},
}
const FOG_PLACE := &"mill"
const FOG_TOP := 0.75   # metres over the water: the road comes out of it at the bank, and a cabin is above it
const DENSITY := 0.65   # for each metre of depth, at the height of the passage between night and day
const PHONE_MOST := 0.67 # a phone has no patches, and more than this share would take the colour of the water
const NIGHT := 0.40     # the share of the haze at night
const DAY := 0.18       # and of the patches by day; the height fog has none then
const SNOWED := 0.5     # from this much of a blizzard on there is none
const GATHER := 3.0     # shares a second: it is there before the passage is over
const THIN := 1.0/60.0  # and is gone within a minute after it, so that one can still drive into it
const DOOR := 1.2       # shares a second, on the way under a roof and out again, and off the ground
# The patches. Metres over the water, and the share of each sheet: many faint ones, so that a wall that
# stands in the haze shows no step where they cut it.
const SHEETS := [Vector2(0.3,1.0),Vector2(0.6,0.85),Vector2(0.95,0.6),Vector2(1.35,0.35)]
const GRID := 4.0              # metres between the points that know the ground under them
const LOW := Vector2(2.0,4.0)  # metres over the ground: where it falls away a sheet ends, or it would hang in the air
const THICK := 0.12            # of one sheet, looked at from above, at the height of the passage
const PALER := 0.35            # the lit haze of the day is paler than the fog far away
const FLOWN := Vector2(2.0,5.0) # metres of the van over the water: a van in flight does not part the haze

var env: Environment
var terrain: Terrain
var haze := GraphicsProfile.HAZE_NONE # of the profile
var level := 0.0        # what lies now, 0..1
var outdoors := 1.0     # 0 under the vault
var flying := false     # lab.gd says so
var grounded := 1.0     # 0 in flight
var layers := {}        # id -> Patch, on a PC
var mist: ShaderMaterial # of them all
var van: Node3D         # the patches part round the van and its trailer
var rig: Node3D         # trailer_rig.gd
var _density := 0.0     # as written last: the Environment keeps 32 bits and would never be equal
var _shown: Patch

static func wanted(profile: Dictionary) -> bool:
    return profile.haze>GraphicsProfile.HAZE_NONE and not GraphicsProfile.disabled("haze")

func setup(world: Environment,course: Terrain) -> void:
    env = world
    terrain = course
    env.fog_height = middle(FOG_PLACE).y+FOG_TOP

## The middle of a place, on the water or on the mud.
func middle(id: StringName) -> Vector3:
    var at: Vector2 = PLACES[id].at
    return Vector3(at.x,floor_at(at.x,at.y),at.y)

## The ground there, or the water over it.
func floor_at(x: float,z: float) -> float:
    return maxf(Terrain.sample(x,z),terrain.water_y_at_contact(Vector3(x,-INF,z)))

## What the profile asks for. Call it again with another one: nothing of the former stays.
func apply_profile(profile: Dictionary,van_body: Node3D,trailer_rig: Node3D) -> void:
    haze = profile.haze
    van = van_body
    rig = trailer_rig
    for node in get_children():
        remove_child(node)
        node.free()
    layers.clear()
    mist = null
    _shown = null
    set_process(false)
    if haze==GraphicsProfile.HAZE_NONE:
        _write(0.0)
    if haze<GraphicsProfile.HAZE_LAYERS:
        return
    mist = ShaderMaterial.new()
    mist.shader = load(LAYER)
    mist.render_priority = -1 # before the glass of the van and the spray, as the water
    for id: StringName in PLACES:
        var patch := Patch.new()
        patch.name = "Haze_"+id
        patch.position = middle(id)
        patch.half = PLACES[id].half
        patch.material_override = mist
        patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        patch.sorting_offset = 1000.0 # but after the water
        patch.visible = false
        add_child(patch)
        layers[id] = patch
    if DisplayServer.get_name()!="headless":
        _draw_once()

## A PC has no warm-up, so the shader of the patches would be compiled at the first ford. Drawn in the first
## picture, with nothing to see, it is compiled behind the splash.
func _draw_once() -> void:
    var speck := MeshInstance3D.new()
    speck.name = "FirstDraw"
    speck.mesh = QuadMesh.new()
    speck.material_override = mist # `thick` is 0 in it now
    speck.custom_aabb = AABB(Vector3.ONE*-2000.0,Vector3.ONE*4000.0) # wherever the camera looks
    add_child(speck)
    RenderingServer.frame_post_draw.connect(speck.queue_free,CONNECT_ONE_SHOT)

## The share of the haze for a night of 0..1 (after the interpolation of day_night.gd): none by day.
static func share_of(night: float) -> float:
    return maxf(NIGHT*night,smoothstep(0.0,1.0,4.0*night*(1.0-night)))

## Each physics tick, after day_night.gd has painted: `night` and `snow` are its values after the interpolation.
func update_weather(night: float,snow: float,camera_pos: Vector3,indoors: bool) -> void:
    if haze==GraphicsProfile.HAZE_NONE:
        return
    var dt := get_physics_process_delta_time()
    var share := share_of(night)
    level = move_toward(level,share,dt*(GATHER if share>level else THIN))
    outdoors = move_toward(outdoors,0.0 if indoors else 1.0,dt*DOOR)
    grounded = move_toward(grounded,0.0 if flying else 1.0,dt*DOOR)
    var open := outdoors*(1.0-smoothstep(0.0,SNOWED,snow))
    var most := 1.0 if mist!=null else PHONE_MOST
    # In steps too small to be seen, so that a slow change does not write on every tick.
    _write(snappedf(DENSITY*minf(level,most)*open*grounded*_nearness(FOG_PLACE,camera_pos),0.001))
    if mist!=null:
        _drift(maxf(level,DAY)*open,night,camera_pos)

static func _nearness(id: StringName,camera_pos: Vector3) -> float:
    var place: Dictionary = PLACES[id]
    return 1.0-smoothstep(0.5,1.0,place.at.distance_to(Vector2(camera_pos.x,camera_pos.z))/place.reach)

func _write(density: float) -> void:
    if density!=_density:
        _density = density
        env.fog_height_density = density

func _drift(amount: float,night: float,camera_pos: Vector3) -> void:
    _shown = null
    for id: StringName in layers:
        var patch: Patch = layers[id]
        var near := _nearness(id,camera_pos)
        if near>0.0 and patch.mesh==null:
            patch.grow(floor_at)
        var thick: float = amount*near*PLACES[id].share
        patch.visible = patch.mesh!=null and thick>0.01
        if patch.visible:
            _shown = patch
            mist.set_shader_parameter(&"thick",THICK*thick)
            mist.set_shader_parameter(&"tint",env.fog_light_color.lerp(Color.WHITE,PALER*(1.0-night)))
    set_process(_shown!=null)

func _process(_dt: float) -> void:
    if not is_instance_valid(van):
        return
    var at := van.global_position
    mist.set_shader_parameter(&"van",at)
    mist.set_shader_parameter(&"tow",rig.attached.global_position if is_instance_valid(rig) and is_instance_valid(rig.attached) else at)
    mist.set_shader_parameter(&"parted",1.0-smoothstep(FLOWN.x,FLOWN.y,at.y-_shown.position.y))

## The patch of one place: a few flat sheets in one mesh. It grows by a row of points on each tick from the
## moment the camera comes within reach, where nothing of it is to be seen yet: asking for the ground takes time.
## UV.x: the share of the sheet, 0 at the rim. UV.y: metres over the ground or the water.
class Patch extends MeshInstance3D:
    var half: Vector2
    var row := 0
    var vertices := PackedVector3Array()
    var uvs := PackedVector2Array()
    var indices := PackedInt32Array()

    ## How much is left at `p`, -1..1 from side to side: the patch fades away towards its rim.
    static func rim(p: Vector2) -> float:
        return 1.0-smoothstep(0.55,1.0,pow(pow(p.x,4.0)+pow(p.y,4.0),0.25))

    func grow(floor_at: Callable) -> void:
        var size := Vector2i((half*2.0/GRID).ceil())
        var n := SHEETS.size()
        for i in size.x+1:
            var p := Vector2(i,row)/Vector2(size)*2.0-Vector2.ONE
            var inside := rim(p)
            p *= half
            var deep: float = position.y-floor_at.call(position.x+p.x,position.z+p.y)
            for sheet: Vector2 in SHEETS:
                vertices.append(Vector3(p.x,sheet.x,p.y))
                uvs.append(Vector2(inside*sheet.y*(1.0-smoothstep(LOW.x,LOW.y,sheet.x+deep)),sheet.x+deep))
            if row==0 or i==0:
                continue
            for k in n:
                var d := vertices.size()-n+k
                var c := d-n
                var b := d-(size.x+1)*n
                var a := b-n
                # Nothing of it shows where it lies in the ground or beyond the rim.
                if maxf(maxf(uvs[a].y,uvs[b].y),maxf(uvs[c].y,uvs[d].y))>0.0 and maxf(maxf(uvs[a].x,uvs[b].x),maxf(uvs[c].x,uvs[d].x))>0.0:
                    indices.append_array([a,b,c,b,d,c])
        row += 1
        if row<=size.y:
            return
        var arrays := []
        arrays.resize(Mesh.ARRAY_MAX)
        arrays[Mesh.ARRAY_VERTEX] = vertices
        arrays[Mesh.ARRAY_TEX_UV] = uvs
        arrays[Mesh.ARRAY_INDEX] = indices
        var made := ArrayMesh.new()
        made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
        mesh = made
        vertices.clear()
        uvs.clear()
        indices.clear()
