// What the shaders of the trees share: which level draws a tree, its wind and its snow.
// The vertices come from art/tools/build_forest.py, a tree 1 high with its foot in the origin:
// COLOR rgb the tone (0.5 is the tint of the tree), a 0 for bark, else the tone of the far tree at this place;
// UV    the way to the outline of the far tree: x times the distance from the trunk, y up;
// UV2   x the wind, 0 at the root .. 1 at the tips, -1 in a far tree; y how well the place holds snow.
// INSTANCE_CUSTOM (forest_visuals.gd): rgb the tint of the tree, a its phase in the wind.
#include "res://snow_tone.gdshaderinc"

// How much snow lies (winter_weather.gd through forest_visuals.gd).
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;
// Metres from the camera to the foot of a tree: the near level draws it closer than this, the far one from here on.
uniform float hand_over = 45.0;

const float DRAW_IN = 8.0;  // the last metres in which a near tree takes the outline of the far one
const float WIND_REACH = 0.7; // of the hand-over: a tree further than this hardly moves, at the draw-in not at all
const vec3 WIND = vec3(0.82, 0.0, 0.57); // where the snow flakes of winter_weather.gd are blown to, about
const float SWAY = 0.012;   // of the height of the tree: how far its top leans
const float FLUTTER = 0.007; // and how far the tips of the boughs move
const float TAU_ = 6.2831853;

// True when the other level draws this tree. Both levels ask here, with the same foot and the same
// eye, so that a tree is never drawn twice and never missing.
bool other_level(float mark, highp float away) {
    return (mark < -0.5) == (away < hand_over);
}

// 0 for a tree near the camera, 1 for one about to be handed over.
float drawn_in(highp float away) {
    return smoothstep(hand_over - DRAW_IN, hand_over, away);
}

// Where a vertex of a near tree is: moved by the wind near the camera, at rest further away, on the
// outline of the far tree at the end. `turn` is the basis of the tree in the world.
vec3 near_place(vec3 at, vec2 morph, float weight, float phase, mat3 turn, highp float away, highp float time) {
    vec3 outline = vec3(at.x * morph.x, at.y + morph.y, at.z * morph.x);
    float calm = 1.0 - smoothstep(hand_over * 0.35, hand_over * WIND_REACH, away);
    float beat = time * 1.1 + phase * 2.5;
    float lean = (0.6 + sin(beat) + 0.35 * sin(beat * 2.3 + phase * TAU_)) * at.y * at.y * SWAY;
    float shake = sin(time * 4.3 + phase * TAU_ + (at.x + at.z) * 14.0 + at.y * 9.0) * weight * FLUTTER;
    vec3 wind = WIND * turn / length(turn[1]); // into the space of the tree
    vec3 moved = at + (wind * (lean + shake) + vec3(0.0, shake * 0.6, 0.0)) * calm;
    return mix(moved, outline, drawn_in(away));
}

// The faces that look down turn outwards on the way to the outline: dark as they are, they would leave
// specks on it.
vec3 drawn_in_normal(vec3 normal, vec3 at, float in_) {
    vec3 out_ = normalize(vec3(at.x, 0.3 * length(at.xz) + 0.001, at.z));
    return normal.y < 0.0 ? normalize(mix(normal, out_, in_)) : normal;
}

// 1 when the camera is in among the leaves, `eye` from the foot of a tree of this height. They fold to
// the trunk then: a tree stops nobody, and the shade under its boughs would fill the screen.
float parted(vec3 eye, float height) {
    vec3 at = eye / height;
    return (1.0 - smoothstep(0.24, 0.34, length(at.xz))) * smoothstep(0.08, 0.2, at.y) * (1.0 - smoothstep(1.05, 1.2, at.y));
}

// The colour of a vertex in summer: near the hand-over the light and dark of the boughs go over
// into the tone of the far tree.
vec3 summer_tone(vec4 tone, vec3 tint, float in_) {
    return tone.a < 0.01 ? tone.rgb : mix(tone.rgb, vec3(tone.a), in_) * tint * 2.0;
}

// Snow comes to the best places first and leaves them last; a place with 0 never gets any.
vec3 snowed(vec3 tone, float hold) {
    float lies = smoothstep(0.75 - hold * 0.65, 1.15 - hold * 0.45, snow_cover) * hold;
    return mix(tone, mix(SNOW_LOW, SNOW_HIGH, 0.35 + hold * 0.5), lies);
}
