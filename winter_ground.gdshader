shader_type spatial;
render_mode diffuse_burley;
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;
varying vec3 ground_world;
varying float upward;

float grain(vec2 p) {
    return fract(sin(dot(mod(p, 4096.0), vec2(127.1, 311.7))) * 43758.5453);
}
float patch(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(grain(i), grain(i + vec2(1.0, 0.0)), f.x),
        mix(grain(i + vec2(0.0, 1.0)), grain(i + 1.0), f.x), f.y);
}
void vertex() {
    ground_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    upward = clamp((MODEL_NORMAL_MATRIX * NORMAL).y, 0.0, 1.0);
    // Centimetres of rendered powder, with wheel physics deliberately unchanged.
    VERTEX.y += 0.023 * snow_cover * upward;
}
void fragment() {
    vec2 p = ground_world.xz;
    float drifts = patch(p * 0.34);
    float powder = patch(p * 5.3);
    float threshold = 0.20 + 0.37 * drifts + 0.17 * powder + 0.16 * (1.0 - upward);
    float visible_snow = smoothstep(threshold - 0.17, threshold + 0.17, snow_cover);
    vec3 snowy = mix(vec3(0.66, 0.74, 0.78), vec3(0.92, 0.96, 0.98),
        0.31 + drifts * 0.52 + powder * 0.12);
    ALBEDO = mix(COLOR.rgb, snowy, visible_snow);
    ROUGHNESS = mix(0.94, 0.85, visible_snow);
    SPECULAR = 0.28;
}
