// What the shaders of the trees share: which level draws a tree, its wind and its snow.
// foliage.gdshader draws the opaque trees of art/tools/build_forest.py, foliage_cards.gdshader the
// trees of a PC (build_forest_pc.py). Their vertices are in the header of each. In both a tree is 1 high
// with its foot in the origin, and INSTANCE_CUSTOM (forest_visuals.gd) is rgb the tint of the tree, a its
// phase in the wind.
#include "res://snow_tone.gdshaderinc"

// How much snow lies (winter_weather.gd through forest_visuals.gd).
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;
// Metres from the camera to the foot of a tree: a level draws the trees from the first distance up to
// the second. The next level starts where this one ends.
uniform float level_from = 0.0;
uniform float level_to = 45.0;
// Further than this no tree moves, and nearer the wind fades in: every level has the same number.
uniform float wind_to = 31.5;

const vec3 WIND = vec3(0.82, 0.0, 0.57); // where the snow flakes of winter_weather.gd are blown to, about
const float SWAY = 0.012;   // of the height of the tree: how far its top leans
const float FLUTTER = 0.007; // and how far the tips of the boughs move
const float TAU_ = 6.2831853;

// True for the one level that draws this tree. Every level asks here, with the same foot and the same
// eye, so that a tree is never drawn twice and never missing.
bool drawn_here(highp float away) {
    return level_from <= away && away < level_to;
}

// 0 for a tree well inside its level, 1 for one about to be handed over to the next, `last` metres later.
float handing_over(highp float away, float last) {
    return smoothstep(level_to - last, level_to, away);
}

// Where the wind has moved a vertex to. `turn` is the basis of the tree in the world.
vec3 blown(vec3 at, float weight, float phase, mat3 turn, highp float away, highp float time) {
    float calm = 1.0 - smoothstep(wind_to * 0.5, wind_to, away);
    float beat = time * 1.1 + phase * 2.5;
    float lean = (0.6 + sin(beat) + 0.35 * sin(beat * 2.3 + phase * TAU_)) * at.y * at.y * SWAY;
    float shake = sin(time * 4.3 + phase * TAU_ + (at.x + at.z) * 14.0 + at.y * 9.0) * weight * FLUTTER;
    // Into the space of the tree. A tree is as wide as high; a plant that a wheel has pressed flat keeps
    // its width, turn[0], and moves as little as it is high, turn[1].
    vec3 wind = WIND * turn * length(turn[1]) / dot(turn[0], turn[0]);
    return at + (wind * (lean + shake) + vec3(0.0, shake * 0.6, 0.0)) * calm;
}

// 1 when the camera is in among the leaves, `eye` from the foot of a tree of this height. They fold to
// the trunk then: a tree stops nobody, and the shade under its boughs would fill the screen. The crown
// gets narrower to its top, and this with it: a camera that passes beside the tree sees it whole.
float parted(vec3 eye, float height) {
    vec3 at = eye / height;
    float reach = mix(0.27, 0.12, clamp((at.y - 0.5) / 0.6, 0.0, 1.0));
    return (1.0 - smoothstep(reach - 0.07, reach, length(at.xz))) * smoothstep(0.08, 0.2, at.y) * (1.0 - smoothstep(1.05, 1.2, at.y));
}

// Snow comes to the best places first and leaves them last; a place with 0 never gets any.
vec3 snowed(vec3 tone, float hold) {
    float lies = smoothstep(0.75 - hold * 0.65, 1.15 - hold * 0.45, snow_cover) * hold;
    return mix(tone, mix(SNOW_LOW, SNOW_HIGH, 0.35 + hold * 0.5), lies);
}
