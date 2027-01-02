// The ground of a phone and of the browser: seen from above (XZ) only, no specular and no normal map.
// Two samples a pixel in summer, with the 97 m patches read at the vertices; the snow reads two more.
// Wetness reads by its tone alone. No anisotropy: a cheaper filter for weak phones.
shader_type spatial;
render_mode diffuse_burley, specular_disabled;
#include "res://ground_surface.gdshaderinc"

uniform sampler2D maps : repeat_enable, filter_linear_mipmap;
// The fog of the scene (ground_visuals.gd): rgb its linear colour and a its density; x the height under which it
// lies as well and y how much thicker it gets there with each metre. What the engine reckons itself at each
// pixel is the same, but dearer: see fragment().
uniform highp vec4 fog_tone = vec4(0.0);
uniform highp vec2 fog_low = vec2(0.0);

// The mip of the patches that a vertex reads: a texel of 3 m (32 across the 97 m). The vertices are
// 0.3 to 0.5 m apart on the road and the dirt strips, up to 20 m on the grass shoulders (median middle
// edge 9.8 m) and 6 by 11 m in the outer ground. A coarser mip would blur the patches near the road,
// a finer one gives the large triangles nothing: there the triangles set the error.
const float PATCH_LOD = 4.0;

// The places on the two other maps, the main one already bent by the patches: xy and zw.
// highp: hundreds of tiles from the origin a mediump coordinate would swim.
varying highp vec4 places;
// What the pixels need of the patches, of the rock and of the colour of the soil:
// x the tone of the patches, y and z how much damp and grit vary it, w the tone of the soil when soaked.
varying vec4 tones;
// For the snow, which needs the patches and the bend of the 13 m pattern at every pixel: linear across
// a large triangle, the bend lets the tile repeat as a lattice. xy the patches, zw the unbent pattern.
varying highp vec4 snow_places;
varying float upward;
varying highp float sunk; // how deep in the low fog, times its thickness: below zero there

void vertex() {
    highp vec2 place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
    vec2 patches = textureLod(maps, BIG * place, PATCH_LOD).rg;
    places = vec4(MID * place + (patches - 0.5) * WARP, FINE * place);
    snow_places = vec4(BIG * place, MID * place);
    tones = vec4(patch_tone(patches.r, UV2.y), fine_gains(UV2.y), soaked_tone(COLOR.rgb));
    upward = clamp((MODEL_NORMAL_MATRIX * NORMAL).y, 0.0, 1.0);
    VERTEX.y += SNOW_RISE * snow_cover * upward;
    upward = UV2.x < 0.0 ? snow_held(upward) : upward;
    sunk = ((MODEL_MATRIX * vec4(VERTEX, 1.0)).y - fog_low.x) * fog_low.y;
}

void fragment() {
    float damp = texture(maps, places.xy).g;
    float grit = texture(maps, places.zw).b;
    float near = 1.0 - smoothstep(12.0, 30.0, length(VERTEX));
    float wet = ground_wet(UV2.x, damp);
    // ground_tone and wet_tone of the include, their parts from the vertices: change them together.
    ALBEDO = COLOR.rgb * (tones.x + (damp - 0.5) * tones.y + (grit - 0.5) * tones.z * near) * mix(1.0, tones.w, wet);
    ROUGHNESS = mix(DRY_ROUGH, WET_ROUGH, wet);
    if (snow_cover > 0.0) {
        // A branch on a uniform: the summer reads none of this. The soil under the snow keeps the
        // summer tone, so nothing jumps when the first snow falls or the last one melts.
        vec3 patches = texture(maps, snow_places.xy).rgb;
        float drifted = texture(maps, snow_places.zw + (patches.rg - 0.5) * WARP).g;
        // The grit itself, not faded by `near`: no line where the fade ends.
        vec4 snow = ground_snow(patches.r, drifted, grit, upward);
        ALBEDO = mix(ALBEDO, snow.rgb, snow.a);
        ROUGHNESS = mix(ROUGHNESS, SNOW_ROUGH, snow.a);
    }
    // The ground is a third of a phone's picture, and with the engine's own fog 3 ms of 36 dearer on a hot weak one.
    FOG = vec4(fog_tone.rgb, 1.0 - exp(min(sunk, -length(VERTEX) * fog_tone.a)));
}
