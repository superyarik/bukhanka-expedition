// The ground of a PC: the same colours with relief from a normal map, and on steep ground the maps
// come from three sides.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://ground_surface.gdshaderinc"

uniform sampler2D maps : repeat_enable, filter_linear_mipmap_anisotropic;
// The slope of the grit: R = -dh/du, G = -dh/dv.
uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 world;
varying vec3 world_up;

const float SNOW_SMOOTH = 0.75; // share of the relief that full snow takes away
const float SNOW_SPECULAR = 0.28;

void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_up = MODEL_NORMAL_MATRIX * NORMAL;
    VERTEX.y += SNOW_RISE * snow_cover * clamp(world_up.y, 0.0, 1.0);
}

// The maps on one plane: patches, damp and grit, and in slope the tilt of the surface along the plane.
// The derivatives come from outside the branch of the slopes, so the mipmaps stay right in it.
vec3 plane(vec2 p, vec2 dx, vec2 dy, float near, float rough, out vec2 slope) {
    vec3 patches = textureGrad(maps, BIG * p, BIG * dx, BIG * dy).rgb;
    vec2 mid = MID * p + (patches.rg - 0.5) * WARP;
    float damp = textureGrad(maps, mid, MID * dx, MID * dy).g;
    float grit = textureGrad(maps, FINE * p, FINE * dx, FINE * dy).b;
    vec2 stones = textureGrad(relief, FINE * p, FINE * dx, FINE * dy).rg * 2.0 - 1.0;
    vec2 clods = textureGrad(relief, mid, MID * dx, MID * dy).rg * 2.0 - 1.0;
    // Row times matrix turns a tilt of the turned tile back into the plane.
    slope = (stones * mat2(normalize(FINE[0]), normalize(FINE[1]))) * near * 0.35
        + (clods * mat2(normalize(MID[0]), normalize(MID[1]))) * rough;
    return vec3(patches.r, damp, grit);
}

void fragment() {
    vec3 up = normalize(world_up);
    vec3 dx = dFdx(world);
    vec3 dy = dFdy(world);
    float near = 1.0 - smoothstep(12.0, 30.0, length(VERTEX));
    float rough = 0.06 + 0.16 * UV2.y; // hummocks, stronger on broken rock
    vec2 slope;
    vec3 tex = plane(world.xz, dx.xz, dy.xz, near, rough, slope);
    vec3 tilt = vec3(slope.x, 0.0, slope.y);
    float steep = 1.0 - smoothstep(0.70, 0.90, up.y);
    if (steep > 0.0) {
        vec2 side = up.xz * up.xz;
        side /= side.x + side.y;
        vec2 along_x;
        vec2 along_z;
        vec3 from_x = plane(world.zy, dx.zy, dy.zy, near, rough, along_x);
        vec3 from_z = plane(world.xy, dx.xy, dy.xy, near, rough, along_z);
        tex = mix(tex, from_x * side.x + from_z * side.y, steep);
        tilt = mix(tilt, vec3(0.0, along_x.y, along_x.x) * side.x + vec3(along_z, 0.0) * side.y, steep);
    }
    float wet = ground_wet(UV2.x, tex.g);
    float upward = clamp(up.y, 0.0, 1.0);
    vec4 snow = snow_cover > 0.0 ? ground_snow(tex.r, tex.g, tex.b, UV2.x < 0.0 ? snow_held(upward) : upward) : vec4(0.0);
    // Water fills the hollows: wet ground is smoother, and it must not turn into a mirror.
    // Snow fills them too, and hides the water and the stone under it.
    float relief_left = (1.0 - 0.6 * wet) * (1.0 - SNOW_SMOOTH * snow.a);
    NORMAL = normalize((VIEW_MATRIX * vec4(normalize(up + tilt * relief_left), 0.0)).xyz);
    SPECULAR = mix(mix(0.5, 0.2, wet), SNOW_SPECULAR, snow.a);
    ALBEDO = mix(COLOR.rgb * ground_tone(tex, UV2.y, near) * wet_tone(wet, COLOR.rgb), snow.rgb, snow.a);
    ROUGHNESS = mix(mix(DRY_ROUGH, WET_ROUGH, wet), SNOW_ROUGH, snow.a);
}
