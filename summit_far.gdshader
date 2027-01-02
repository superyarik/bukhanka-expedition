// The big rock over the mountain hangar from further away than the camera sees (summit.gd): one coarse mesh behind
// everything else. Its depth is squeezed into the last part before the far plane, so the plane cannot cut it. What lies
// before the plane is drawn by the near rock and left out here.
// Unlit, with the light and the haze of the scene as numbers (set_light): its box reaches round the camera wherever
// that is, and the lamps would light it again and again. All is worked out at the corners.
shader_type spatial;
render_mode unshaded, depth_draw_always, cull_back, shadows_disabled, skip_vertex_transform, fog_disabled;
#include "res://snow_tone.gdshaderinc"

uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;
uniform vec3 ambient = vec3(0.4); // linear, as the next ones
uniform vec3 sun_light = vec3(0.9);
uniform vec3 sun_way = vec3(-0.36, 0.8, 0.48); // to the sun, in the world
uniform vec3 haze = vec3(0.45);
uniform float haze_density = 0.004;

const float LAP = 7.0;      // metres before the plane where the coarse rock already shows: it differs from the near one by less
const float REACH = 320.0;  // metres round the middle of the mesh that hold all of it

varying highp float away;
varying highp float plane;
varying vec3 tone;

vec3 to_linear(vec3 c) {
    return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

vec3 to_srgb(vec3 c) {
    return max(1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, vec3(0.0));
}

void vertex() {
    highp vec3 seen = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
    away = -seen.z;
    // The far plane out of the projection, whichever way the depth runs.
    highp float a = PROJECTION_MATRIX[2][2];
    highp float b = PROJECTION_MATRIX[3][2];
    plane = a < 0.0 ? b / (1.0 + a) : b / (a - 1.0);
    // A depth that is straight in 1 / away, as the real one is, so that flat faces stay flat.
    highp float here = -a + b / (0.97 * plane);
    highp float endless = -a + b / (0.9995 * plane);
    highp vec4 at = PROJECTION_MATRIX * vec4(seen, 1.0);
    at.z = endless * away - (endless - here) * (plane - LAP) * (1.0 + 0.0006 * UV.x); // UV.x: what lies on a face
    // All of it before the plane: nothing to draw.
    highp vec3 middle = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
    POSITION = length(middle) + REACH < plane ? vec4(0.0, 0.0, 0.0, 1.0) : at;
    // As ground_snow of the near rock, without its patches.
    float bare = 0.47 + 0.16 * (1.0 - snow_held(NORMAL.y));
    vec3 face = to_linear(mix(COLOR.rgb, mix(SNOW_LOW, SNOW_HIGH, 0.6), smoothstep(bare - 0.22, bare + 0.22, snow_cover)));
    // As the engine lights the near rock: the sun comes in a second pass with its shadow, and the two are added as
    // they are seen, in sRGB. The rock is not turned in the world.
    float clear = exp(-length(seen) * haze_density);
    tone = to_srgb(mix(haze, face * ambient, clear)) + to_srgb(face * sun_light * max(dot(NORMAL, sun_way), 0.0) * clear);
}

void fragment() {
    if (away < plane - LAP) {
        discard;
    }
    ALBEDO = tone;
    ALPHA = COLOR.a;
}
