// The ground of a phone and of the browser: seen from above (XZ) only, three samples, no specular
// and no normal map. Wetness reads by its tone alone.
shader_type spatial;
render_mode diffuse_burley, specular_disabled;
#include "res://ground_surface.gdshaderinc"

varying vec2 place; // world XZ

void vertex() {
    place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
    vec3 patches = texture(maps, BIG * place).rgb;
    float damp = texture(maps, MID * place + (patches.rg - 0.5) * WARP).g;
    float grit = texture(maps, FINE * place).b;
    float near = 1.0 - smoothstep(12.0, 30.0, length(VERTEX));
    float wet = ground_wet(UV2.x, damp);
    ALBEDO = COLOR.rgb * ground_tone(vec3(patches.r, damp, grit), UV2.y, near) * wet_tone(wet, COLOR.rgb);
    ROUGHNESS = mix(DRY_ROUGH, WET_ROUGH, wet);
}
