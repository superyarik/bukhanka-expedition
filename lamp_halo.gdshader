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

void fragment() {
    float away = max(1.0 - length(UV * 2.0 - 1.0), 0.0);
    ALBEDO = tint;
    ALPHA = away * away * strength * facing;
}
