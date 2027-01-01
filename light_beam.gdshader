shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The light of one lamp seen in the air (light_beams.gd). The mesh is only the border of the beam: each point of it
// looks along its ray and adds up what lies in the beam there, so the beam has no surface and no edge. Neither the
// screen nor its depth is read. The ray ends at the ground under the wheels, which light_beams.gd knows; the rest of
// the world hides the beam by the depth test.
#include "additive_tone.gdshaderinc"

uniform vec3 tint : source_color;
uniform float strength = 0.0;
uniform vec2 spread = vec2(0.25, 0.12); // half the width and half the height of the beam for each metre
uniform float lens = 0.36;              // metres from the point of the cone, which lies behind the glass, to the glass
uniform float reach = 8.0;              // metres from the glass to the end, or to what stands in the way
uniform float fade = 8.0;               // metres from the glass to where the free beam has faded away
uniform vec3 ground = vec3(1.0, 0.0, 50.0); // metres over the ground at p: p.y * ground.x + p.z * ground.y + ground.z
uniform float fog = 0.0;                // density of the fog between the beam and the eye

const int STEPS = 8;
varying vec3 at;  // in the frame of the lamp, which looks to -Z
varying vec3 eye;

void vertex() {
    // The mesh is a cone round and one wide: z is 0 at the glass and 1 at the end.
    float along = lens + reach * VERTEX.z;
    VERTEX = vec3(VERTEX.xy * spread * along, lens - along);
    at = VERTEX;
    eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
    vec3 way = at - eye;
    float enter = length(way);
    way /= enter;
    // Where the ray comes out of the cone: there the cone is round and as wide as it is long.
    vec3 e = vec3(eye.xy / spread, lens - eye.z);
    vec3 w = vec3(way.xy / spread, -way.z);
    float a = dot(w.xy, w.xy) - w.z * w.z;
    float b = dot(e.xy, w.xy) - e.z * w.z;
    float c = dot(e.xy, e.xy) - e.z * e.z;
    float leave = a > 0.00001 ? (sqrt(max(b * b - a * c, 0.0)) - b) / a : 1000.0;
    // Out of the end of the beam or at its glass, and into the ground.
    leave = min(leave, ((way.z < 0.0 ? -reach : 0.0) - eye.z) / (abs(way.z) > 0.00001 ? way.z : 0.00001));
    float over = eye.y * ground.x + eye.z * ground.y + ground.z;
    float falls = way.y * ground.x + way.z * ground.y;
    if (over > 0.0 && falls < 0.0) {
        leave = min(leave, over / -falls);
    }
    float stride = max(leave - enter, 0.0) / float(STEPS);
    float sum = 0.0;
    for (int i = 0; i < STEPS; i++) {
        float t = enter + stride * (float(i) + 0.5);
        vec3 p = eye + way * t;
        float along = lens - p.z;
        vec2 q = p.xy / (spread * along);
        float core = max(1.0 - dot(q, q), 0.0);
        float end = max(1.0 + p.z / fade, 0.0);
        sum += core * core * end * end * smoothstep(0.0, min(1.0, 0.3 * reach), reach + p.z) * pow(along + 0.3, -1.25)
                * smoothstep(0.0, 0.25, -p.z)
                * smoothstep(0.0, 0.3, p.y * ground.x + p.z * ground.y + ground.z)
                * smoothstep(0.5, 2.5, t);
    }
    float seen = strength * sum * stride * exp(-fog * enter);
    // Half a step of the 8 bits of the picture, or the faint end would show rings.
    float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
    // The fall-off is in the colour and ALPHA is left alone: see lamp_halo.gdshader.
    ALBEDO = added(max(tint * seen + grain / 255.0, vec3(0.0)));
}
