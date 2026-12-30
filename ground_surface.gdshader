// The ground of a phone and of the browser: seen from above (XZ) only, three samples, no specular
// and no normal map. Wetness reads by its tone alone. The summer skips the snow.
shader_type spatial;
render_mode diffuse_burley, specular_disabled;
#include "res://ground_surface.gdshaderinc"

varying vec2 place; // world XZ
varying float upward;

void vertex() {
    place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
    upward = clamp((MODEL_NORMAL_MATRIX * NORMAL).y, 0.0, 1.0);
    VERTEX.y += SNOW_RISE * snow_cover * upward;
}

void fragment() {
    vec3 patches = texture(maps, BIG * place).rgb;
    float damp = texture(maps, MID * place + (patches.rg - 0.5) * WARP).g;
    float grit = texture(maps, FINE * place).b;
    float near = 1.0 - smoothstep(12.0, 30.0, length(VERTEX));
    float wet = ground_wet(UV2.x, damp);
    ALBEDO = COLOR.rgb * ground_tone(vec3(patches.r, damp, grit), UV2.y, near) * wet_tone(wet, COLOR.rgb);
    ROUGHNESS = mix(DRY_ROUGH, WET_ROUGH, wet);
    if (snow_cover > 0.0) {
        // The grit itself, not faded by `near`: no line where the fade ends.
        vec4 snow = ground_snow(patches.r, damp, grit, upward);
        ALBEDO = mix(ALBEDO, snow.rgb, snow.a);
        ROUGHNESS = mix(ROUGHNESS, SNOW_ROUGH, snow.a);
    }
}
