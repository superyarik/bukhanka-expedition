// What both ground shaders share: the colour of the vertex stays the base, the maps vary it around 1.
// UV2.x is the wetness and UV2.y the rock of the ground mesh (expedition_terrain.gd).
uniform sampler2D maps : repeat_enable, filter_linear_mipmap_anisotropic;

// Turned and divided by the size of its tile, so that the three grids never line up with each other
// or with the road: 97 m of patches, 13 m of the main pattern, 1.7 m of grit.
const mat2 BIG = mat2(vec2(0.799, 0.602), vec2(-0.602, 0.799)) * (1.0 / 97.0);
const mat2 MID = mat2(vec2(0.326, 0.946), vec2(-0.946, 0.326)) * (1.0 / 13.0);
const mat2 FINE = mat2(vec2(0.891, -0.454), vec2(0.454, 0.891)) * (1.0 / 1.7);
const float WARP = 0.6;     // tiles of the main pattern that the large maps bend it by, against repeating
const float WET_PALE = 0.68;  // the tone of soaked pale clay
const float WET_DARK = 0.90;  // of mud whose colour is dark already: the place keeps its average
const float DRY_ROUGH = 0.90;
const float WET_ROUGH = 0.45;

// Wet ground with ragged edges; dry ground stays dry.
float ground_wet(float wetness, float damp) {
    return clamp(wetness * (1.0 + (damp - 0.5) * 1.8), 0.0, 1.0);
}

// Water darkens pale soil much and dark mud little.
float wet_tone(float wet, vec3 soil) {
    return mix(1.0, mix(WET_DARK, WET_PALE, smoothstep(0.25, 0.55, soil.r)), wet);
}

// near: 1 up close, 0 from 30 m on.
float ground_tone(vec3 tex, float rock, float near) {
    return 1.0 + (tex.r - 0.5) * mix(0.16, 0.26, rock)
        + (tex.g - 0.5) * mix(0.16, 0.22, rock)
        + (tex.b - 0.5) * mix(0.24, 0.30, rock) * near;
}
