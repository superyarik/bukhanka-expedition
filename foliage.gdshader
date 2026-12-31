// The opaque trees, no texture, everything at the vertices: near and far, all that a phone or a browser
// ever draws. On a PC the same two follow the trees of cards (foliage_cards.gdshader) from 80 and 150 m.
// The undergrowth has it too: its outline is a point in the ground, and its wind goes beyond 1.
// The vertices come from art/tools/build_forest.py:
// COLOR rgb the tone (0.5 is the tint of the tree), a 0 for bark, else the tone of the far tree at this place;
// UV    the way to the outline of the far tree: x times the distance from the trunk, y up;
// UV2   x the wind, 0 at the root .. 1 at the tips, -1 in a far tree;
//       y how well the place holds snow: the fraction / 0.99 here, the whole hundredths on the far tree.
shader_type spatial;
// No shadows: asking for the sun's at every fragment cost a weak phone 0.7 ms of a frame full of trees.
render_mode cull_back, diffuse_burley, specular_disabled, shadows_disabled;
#include "res://foliage.gdshaderinc"

const float DRAW_IN = 8.0; // the last metres in which a near tree takes the outline of the far one

// The faces that look down turn outwards on the way to the outline: dark as they are, they would leave
// specks on it.
vec3 drawn_in_normal(vec3 normal, vec3 at, float in_) {
    vec3 out_ = normalize(vec3(at.x, 0.3 * length(at.xz) + 0.001, at.z));
    return normal.y < 0.0 ? normalize(mix(normal, out_, in_)) : normal;
}

// The colour of a vertex in summer: near the hand-over the light and dark of the boughs go over
// into the tone of the far tree.
vec3 summer_tone(vec4 tone, vec3 tint, float in_) {
    return tone.a < 0.01 ? tone.rgb : mix(tone.rgb, vec3(tone.a), in_) * tint * 2.0;
}

void vertex() {
    // MODEL_MATRIX holds the transform of the instance: its last column is the foot of the tree.
    highp float away = distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz);
    float in_ = 0.0;
    if (!drawn_here(away)) {
        // All vertices in one point behind the camera: no triangle is left to draw.
        VERTEX = vec3(0.0);
        MODELVIEW_MATRIX[3] = vec4(0.0, 0.0, 1.0, 1.0);
    } else if (UV2.x > -0.5) {
        in_ = handing_over(away, DRAW_IN);
        vec3 outline = vec3(VERTEX.x * UV.x, VERTEX.y + UV.y, VERTEX.z * UV.x);
        VERTEX = mix(blown(VERTEX, UV2.x, INSTANCE_CUSTOM.a, mat3(MODEL_MATRIX), away, TIME), outline, in_);
        if (COLOR.a > 0.0) {
            NORMAL = drawn_in_normal(NORMAL, VERTEX, in_);
            VERTEX.xz *= 1.0 - 0.9 * parted(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz, length(MODEL_MATRIX[1].xyz));
        }
    }
    COLOR.rgb = snowed(summer_tone(COLOR, INSTANCE_CUSTOM.rgb, in_), mix(fract(UV2.y) / 0.99, floor(UV2.y) * 0.01, in_));
}

void fragment() {
    ALBEDO = COLOR.rgb;
    ROUGHNESS = 0.94;
}
