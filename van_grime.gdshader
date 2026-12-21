shader_type spatial;
render_mode cull_back, depth_draw_opaque;
uniform float grime : hint_range(0.0, 1.0) = 0.0;
uniform mat4 van_from_world;
varying vec3 van_p;
varying float facing;

float grain(vec3 p) {
    return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}
float noise3(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    f = f*f*(3.0-2.0*f);
    return mix(mix(mix(grain(i),grain(i+vec3(1,0,0)),f.x),
                   mix(grain(i+vec3(0,1,0)),grain(i+vec3(1,1,0)),f.x),f.y),
               mix(mix(grain(i+vec3(0,0,1)),grain(i+vec3(1,0,1)),f.x),
                   mix(grain(i+vec3(0,1,1)),grain(i+vec3(1,1,1)),f.x),f.y),f.z);
}
void vertex() {
    vec3 v = (van_from_world * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    vec3 face = normalize(mat3(van_from_world) * MODEL_NORMAL_MATRIX * NORMAL);
    van_p = v;
    facing = max(face.x*sign(v.x), face.z*sign(v.z));
    VERTEX += NORMAL * 0.0007;
}
void fragment() {
    if (grime < 0.003) { discard; }
    vec3 p = van_p;
    // Leave the interior alone, even where an outer panel shares its paint.
    if (p.y > 0.27 && abs(p.x) < 0.74 && abs(p.z) < 1.80 && p.y < 1.92) { discard; }
    if (p.y > 0.68 && p.y < 1.88 && facing < 0.02) { discard; }
    float wash_band = 1.0-smoothstep(-0.15, 1.42, p.y);
    float arch = 1.0-smoothstep(0.07, 0.83, abs(abs(p.z)-1.12));
    float clump = noise3(p*vec3(13.0,17.0,8.0))*0.73 + noise3(p*41.0)*0.27;
    float cutoff = 1.03 - grime*(0.39 + 0.50*wash_band + 0.15*arch);
    if (clump < cutoff) { discard; }
    float tint = noise3(p*23.0);
    ALBEDO = mix(vec3(0.15,0.083,0.043),vec3(0.37,0.227,0.136),tint);
    ROUGHNESS = mix(0.39,0.91,tint);
    SPECULAR = 0.34;
}
