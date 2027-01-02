// What both ground shaders share: the colour of the vertex stays the base, the maps vary it around 1.
// UV2.x is the wetness and UV2.y the rock of the ground mesh (expedition_terrain.gd). Less than 0 wet: dry rock whose
// walls hold no snow (tools/bake_summit.gd).
// Each shader declares the sampler of the maps itself: their filters differ.
#include "res://snow_tone.gdshaderinc"

// How much snow lies (winter_weather.gd through ground_visuals.gd).
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;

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
const float SNOW_ROUGH = 0.85;
const float SNOW_RISE = 0.023; // metres of rendered powder, the wheel physics unchanged

// Wet ground with ragged edges; dry ground stays dry.
float ground_wet(float wetness, float damp) {
    return clamp(wetness * (1.0 + (damp - 0.5) * 1.8), 0.0, 1.0);
}

// Water darkens pale soil much and dark mud little.
float soaked_tone(vec3 soil) {
    return mix(WET_DARK, WET_PALE, smoothstep(0.25, 0.55, soil.r));
}

float wet_tone(float wet, vec3 soil) {
    return mix(1.0, soaked_tone(soil), wet);
}

// The tone by the patches alone, and how much damp and grit vary it (x and y): more on broken rock.
float patch_tone(float patches, float rock) {
    return 1.0 + (patches - 0.5) * mix(0.16, 0.26, rock);
}

vec2 fine_gains(float rock) {
    return vec2(mix(0.16, 0.22, rock), mix(0.24, 0.30, rock));
}

// tex: patches, damp and grit. near: 1 up close, 0 from 30 m on.
float ground_tone(vec3 tex, float rock, float near) {
    vec2 gains = fine_gains(rock);
    return patch_tone(tex.r, rock) + (tex.g - 0.5) * gains.x + (tex.b - 0.5) * gains.y * near;
}

// Snow lies as in winter_ground.gdshader, but its two noises come from the maps already sampled:
// drifts of about 3 and 24 m from damp and patches, powder from grit, both spread as that noise was.
// Returns the colour of the snow and, in a, how much of the place it covers: less on slopes.
vec4 ground_snow(float patches, float damp, float grit, float upward) {
    float drifts = clamp(0.5 + (damp - 0.5) + (patches - 0.5) * 0.75, 0.0, 1.0);
    float powder = clamp(0.5 + (grit - 0.5) * 1.25, 0.0, 1.0);
    float threshold = 0.20 + 0.37 * drifts + 0.17 * powder + 0.16 * (1.0 - upward);
    return vec4(mix(SNOW_LOW, SNOW_HIGH, 0.31 + drifts * 0.52 + powder * 0.12),
        smoothstep(threshold - 0.17, threshold + 0.17, snow_cover));
}
