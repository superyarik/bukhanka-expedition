extends Node
## Owns the palette for both toggles, so a blizzard never overwrites the night sky.
signal repainted(snow: float) # the light has changed
var enabled := false
var blend := 0.0
var env: Environment
var sky: ProceduralSkyMaterial
var sun: DirectionalLight3D
var painted_night := -1.0
var painted_snow := -1.0
var original_fog: Color
var original_ambient: Color
var original_top: Color
var original_horizon: Color
var original_ground_horizon: Color
var original_bottom: Color

func setup(world: Environment, light: DirectionalLight3D) -> void:
    env = world
    sky = env.sky.sky_material as ProceduralSkyMaterial
    sun = light
    original_fog = env.fog_light_color
    original_ambient = env.ambient_light_color
    original_top = sky.sky_top_color
    original_horizon = sky.sky_horizon_color
    original_ground_horizon = sky.ground_horizon_color
    original_bottom = sky.ground_bottom_color

func toggle() -> void:
    enabled = not enabled

func advance(dt: float, snow: float) -> void:
    blend = move_toward(blend,1.0 if enabled else 0.0,dt*1.35)
    if is_equal_approx(blend,painted_night) and is_equal_approx(snow,painted_snow):
        return
    painted_night = blend
    painted_snow = snow
    var t := smoothstep(0.0,1.0,blend)
    env.fog_density = lerpf(lerpf(0.0040,0.034,snow),lerpf(0.0048,0.024,snow),t)
    env.fog_light_color = original_fog.lerp(Color("#bdcbd5"),snow).lerp(Color("#25394e").lerp(Color("#485769"),snow),t)
    env.ambient_light_color = original_ambient.lerp(Color("#91acd3"),t)
    env.ambient_light_energy = lerpf(lerpf(0.55,0.83,snow),lerpf(0.116,0.153,snow),t)
    sun.light_energy = lerpf(lerpf(0.92,0.31,snow),lerpf(0.10,0.063,snow),t)
    sun.light_color = Color.WHITE.lerp(Color("#91aada"),t)
    sky.sky_top_color = original_top.lerp(Color("#8296a7"),snow).lerp(Color("#080e22").lerp(Color("#1e2e43"),snow),t)
    sky.sky_horizon_color = original_horizon.lerp(Color("#cad5de"),snow).lerp(Color("#344966").lerp(Color("#4b6076"),snow),t)
    sky.ground_horizon_color = original_ground_horizon.lerp(Color("#bac8d1"),snow).lerp(Color("#25394e").lerp(Color("#465b70"),snow),t)
    sky.ground_bottom_color = original_bottom.lerp(Color("#9cacb9"),snow).lerp(Color("#182532").lerp(Color("#34445b"),snow),t)
    repainted.emit(snow)
