shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The halo of one lamp (lamp_halos.gd): a soft round spot that always faces the camera.

uniform vec3 tint : source_color;
uniform float size = 0.45;
uniform float strength = 0.0;
varying float facing;

void vertex() {
    vec3 centre = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
    vec3 outward = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * vec3(0.0, 0.0, 1.0));
    vec3 to_camera = normalize(-centre);
    // Seen from behind the lamp there is no glare, also where a corner does not hide the square.
    facing = smoothstep(-0.05, 0.45, dot(outward, to_camera));
    // Towards the camera, so that the lamp's own panel does not cut the square. The depth test
    // stays: the body hides the halo of a lamp behind it.
    centre += to_camera * 0.2;
    POSITION = PROJECTION_MATRIX * vec4(centre + vec3(VERTEX.xy * size, 0.0), 1.0);
}

// The Compatibility renderer turns ALBEDO into linear light and back with two approximations, and the
// pair is not exact: it loses the faint end of a fall-off. These are the engine's own formulas.
vec3 to_linear(vec3 c) {
    return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

void fragment() {
    float away = max(1.0 - length(UV * 2.0 - 1.0), 0.0);
    // The fall-off is in the colour and ALPHA stays 1. Godot 4.8 draws the extra light passes with
    // the blend "one, one" and does not set it again for the next blend_add material: when a halo
    // came first among the transparent things, ALPHA was ignored and it showed as a bright square.
    vec3 wanted = max(1.055 * pow(to_linear(tint), vec3(1.0 / 2.4)) - 0.055, vec3(0.0))
            * (away * away * strength * facing);
    // The colour that comes out of the engine's two conversions as `wanted` (Newton's method).
    vec3 goal = pow((wanted + 0.055) / 1.055, vec3(2.4));
    vec3 colour = wanted + 0.03;
    for (int i = 0; i < 3; i++) {
        colour -= (to_linear(colour) - goal) / (colour * (colour * 0.915918033 + 1.364342222) + 0.012522878);
    }
    ALBEDO = colour;
}
