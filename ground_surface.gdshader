// The ground of a phone and of the browser: seen from above (XZ) only, two samples a pixel, no specular
// and no normal map. The 97 m patches are read at the vertices. Wetness reads by its tone alone.
// The summer skips the snow. No anisotropy: a cheaper filter for weak phones.
shader_type spatial;
render_mode diffuse_burley, specular_disabled;
#include "res://ground_surface.gdshaderinc"

uniform sampler2D maps : repeat_enable, filter_linear_mipmap;

// The mip of the patches that a vertex reads: a texel of 3 m (32 across the 97 m). The vertices are
// 0.3 to 0.5 m apart in the near strips and 6 by 11 m in the outer ground. A coarser mip would blur the
// patches near the road, a finer one gives the outer ground nothing: there the triangles set the error.
const float PATCH_LOD = 4.0;

// The places on the two other maps, the main one already bent by the patches: xy and zw.
// highp: hundreds of tiles from the origin a mediump coordinate would swim.
varying highp vec4 places;
// What the pixels need of the patches, of the rock and of the colour of the soil:
// x the tone of the patches, y and z how much damp and grit vary it, w the tone of the soil when soaked.
varying vec4 tones;
varying vec2 lie; // for the snow: the patches, and how much the surface looks up

void vertex() {
    highp vec2 place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
    vec2 patches = textureLod(maps, BIG * place, PATCH_LOD).rg;
    places = vec4(MID * place + (patches - 0.5) * WARP, FINE * place);
    tones = vec4(patch_tone(patches.r, UV2.y), fine_gains(UV2.y), soaked_tone(COLOR.rgb));
    lie = vec2(patches.r, clamp((MODEL_NORMAL_MATRIX * NORMAL).y, 0.0, 1.0));
    VERTEX.y += SNOW_RISE * snow_cover * lie.y;
}

void fragment() {
    float damp = texture(maps, places.xy).g;
    float grit = texture(maps, places.zw).b;
    float near = 1.0 - smoothstep(12.0, 30.0, length(VERTEX));
    float wet = ground_wet(UV2.x, damp);
    ALBEDO = COLOR.rgb * (tones.x + (damp - 0.5) * tones.y + (grit - 0.5) * tones.z * near) * mix(1.0, tones.w, wet);
    ROUGHNESS = mix(DRY_ROUGH, WET_ROUGH, wet);
    if (snow_cover > 0.0) {
        // The grit itself, not faded by `near`: no line where the fade ends.
        vec4 snow = ground_snow(lie.x, damp, grit, lie.y);
        ALBEDO = mix(ALBEDO, snow.rgb, snow.a);
        ROUGHNESS = mix(ROUGHNESS, SNOW_ROUGH, snow.a);
    }
}
