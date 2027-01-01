extends Node3D
## Low haze over the water and in the hollows, on every profile the engine's own height fog: no layer, no
## shader and no draw call. The height term of GL Compatibility asks only how deep a place lies under
## fog_height, in world metres, not how far away it is, and the sky does not read it. The map lies between
## -30 and +45 m, so one level for all of it cannot be: the level is that of the low place that the camera
## is near, and elsewhere the haze is zero, which the engine's shader skips.
## Only fog_height and fog_height_density are written here. The density and the colour of the fog stay with
## day_night.gd. --gfx-disable=haze: there is no such node.
const GraphicsProfile = preload("res://graphics_profile.gd")

## `at`: the middle, on the water or on the mud. `top`: metres of haze above it, low enough for the road to
## come out of it at the bank: the engine veils what is near as much as what is far, and a level over the
## whole road would only wash the picture out. `reach`: metres from the camera to the middle at which the
## haze begins to gather; it is all there at half of them.
const PLACES := {
    &"mill":{"at":Vector3(-4.0,-0.305,239.0),"top":0.75,"reach":150.0},
    &"stone":{"at":Vector3(468.0,2.844,65.0),"top":0.85,"reach":160.0},
    &"pond":{"at":Vector3(-126.0,-0.735,-339.0),"top":0.75,"reach":150.0},
    &"clay":{"at":Vector3(228.0,15.29,-199.0),"top":0.35,"reach":110.0},
}
const DENSITY := 0.65   # for each metre of depth, at the height of the passage between night and day
const NIGHT := 0.40     # the share of it at night
const DAY := 0.18       # and by day
const SNOWED := 0.5     # from this much of a blizzard on there is none
const UNDER_EYE := 0.5  # metres: the haze stays below the eye, so that the cabin is never full of it
const GATHER := 3.0     # shares a second: it is there before the passage is over
const THIN := 1.0/60.0  # and lies for most of a minute after it
const DOOR := 1.2       # shares a second, on the way under a roof and out again

var env: Environment
var level := DAY        # what lies now, 0..1
var outdoors := 1.0     # 0 under the vault
var _density := 0.0     # as written last: the Environment keeps 32 bits and would never be equal
var _height := 0.0

static func wanted(profile: Dictionary) -> bool:
    return profile.haze>GraphicsProfile.HAZE_NONE and not GraphicsProfile.disabled("haze")

func setup(world: Environment) -> void:
    env = world

## The share of the haze for a night of 0..1 (after the interpolation of day_night.gd).
static func share_of(night: float) -> float:
    return maxf(lerpf(DAY,NIGHT,night),smoothstep(0.0,1.0,4.0*night*(1.0-night)))

## Each physics tick, after day_night.gd has painted: `night` and `snow` are its values after the interpolation.
func update_weather(night: float,snow: float,camera_pos: Vector3,indoors: bool) -> void:
    var dt := get_physics_process_delta_time()
    var share := share_of(night)
    level = move_toward(level,share,dt*(GATHER if share>level else THIN))
    outdoors = move_toward(outdoors,0.0 if indoors else 1.0,dt*DOOR)
    var density := 0.0
    var height := _height
    for id: StringName in PLACES:
        var place: Dictionary = PLACES[id]
        var away: float = camera_pos.distance_to(place.at)
        if away<place.reach: # no two of them reach the same spot
            density = DENSITY*level*outdoors*(1.0-smoothstep(0.0,SNOWED,snow))*(1.0-smoothstep(0.5,1.0,away/place.reach))
            height = minf(place.at.y+place.top,camera_pos.y-UNDER_EYE)
            break
    # In steps too small to be seen, so that a slow change does not write on every tick.
    density = snappedf(density,0.001)
    if density!=_density:
        _density = density
        env.fog_height_density = density
    height = snappedf(height,0.01)
    if density>0.0 and height!=_height:
        _height = height
        env.fog_height = height
