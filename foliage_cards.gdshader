// The trees that a PC draws near the camera: bark and branches from the atlas, cut out by its alpha.
// A phone and a browser never load this file, its meshes or its atlas (forest_visuals.gd).
// The vertices come from art/tools/build_forest_pc.py:
// COLOR rgb the tone (0.5 is the tint of the tree), a 0 for bark, else the light on the lower side of a card;
// UV    the place in the atlas;
// UV2   x the wind, 0 at the root .. 1 at the tips, y how well the place holds snow;
// CUSTOM0 xyz the way to the place in the next, sparser level, w the number of the bough, 0 for the trunk.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
#include "res://foliage.gdshaderinc"

// art/tools/build_foliage.py: tones around 0.5, no colours to decode. Its mipmaps keep the share of the
// picture that passes the alpha test (preserve_alpha_test_coverage in its .import).
uniform sampler2D atlas : filter_linear_mipmap_anisotropic, repeat_disable;

// The full tree goes over into the sparse one on its last metres, slowly enough not to be seen.
const float THIN_OUT = 14.0;
// Boughs of its own for every tree, by its phase and the number of the bough. The limits, in heights of a tree:
const float TURN = 0.26;    // radians round the trunk
const float LONGER = 0.06;  // of the reach of a bough
const float LOWER = 0.12;   // of the reach too: how much higher or lower it ends
const float BEND = 0.012;   // how far the whole trunk is off a straight line

// Between these the tree goes over to the look of the opaque one that comes next: no picture, no light
// through the leaves, and the leaves close up, as there are no gaps between them any more at that size.
const float PLAIN_FROM = 30.0; // metres
const float PLAIN_TO = 80.0;
const float THICKER = 0.5; // so much more alpha
// The light and dark of single leaves would glitter there while the camera moves: so much of it goes, and
// the mean of the picture, 0.5, stays.
const float CALM = 0.6;
const float CALM_FROM = 8.0; // metres
const float CALM_TO = 30.0;

// Of the light that comes through a leaf.
const float SHINE = 0.18;

varying float v_below; // the light on the lower side of a card, 0 for bark
varying float v_hold;  // how well the place holds snow
varying float v_plain; // 1 where the tree looks like the opaque one
varying float v_calm;  // how much of the light and dark of the picture is gone

vec3 own_shape(vec3 at, float bough, float phase) {
    if (bough > 0.0) {
        vec3 own = fract(bough * vec3(61.7, 23.3, 97.1) + phase * vec3(7.3, 13.9, 5.7)) * 2.0 - 1.0;
        float angle = own.x * TURN;
        float longer = 1.0 + own.y * LONGER;
        at.y += own.z * LOWER * length(at.xz);
        at.xz = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * at.xz * longer;
    }
    at.xz += BEND * 0.35 * (vec2(sin(at.y * 4.0 + phase * TAU_), cos(at.y * 3.1 + phase * 11.0)) - vec2(sin(phase * TAU_), cos(phase * 11.0)));
    return at;
}

void vertex() {
    highp float away = distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz);
    if (!drawn_here(away)) {
        VERTEX = vec3(0.0);
        MODELVIEW_MATRIX[3] = vec4(0.0, 0.0, 1.0, 1.0);
    } else {
        vec3 at = own_shape(VERTEX + CUSTOM0.xyz * handing_over(away, THIN_OUT), CUSTOM0.w, INSTANCE_CUSTOM.a);
        VERTEX = blown(at, UV2.x, INSTANCE_CUSTOM.a, mat3(MODEL_MATRIX), away, TIME);
        if (COLOR.a > 0.0) {
            VERTEX.xz *= 1.0 - 0.9 * parted(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz, length(MODEL_MATRIX[1].xyz));
        }
    }
    v_below = COLOR.a;
    v_hold = UV2.y;
    v_plain = smoothstep(PLAIN_FROM, PLAIN_TO, away);
    v_calm = max(CALM * smoothstep(CALM_FROM, CALM_TO, away), v_plain);
    COLOR.rgb = COLOR.a < 0.01 ? COLOR.rgb : COLOR.rgb * INSTANCE_CUSTOM.rgb * 2.0;
}

void fragment() {
    vec4 picture = texture(atlas, UV);
    vec3 tone = COLOR.rgb * mix(picture.rgb * 2.0, vec3(1.0), v_calm);
    float hold = v_hold;
    if (!FRONT_FACING) {
        if (v_below < 0.01) {
            discard; // a trunk stops no camera: from inside there is nothing to see of it, as on a phone
        }
        // The light falls on a crown, not on single cards: a card seen from behind keeps its normal.
        NORMAL = -NORMAL;
        tone *= v_below;
        hold *= 0.3;
    }
    // Between the needles, where the picture is dark, the snow does not lie.
    ALBEDO = snowed(tone, hold * mix(smoothstep(0.15, 0.55, picture.g), 1.0, v_plain));
    BACKLIGHT = ALBEDO * SHINE * step(0.01, v_below) * (1.0 - v_plain);
    ROUGHNESS = 0.94;
    ALPHA = picture.a * (1.0 + THICKER * v_plain);
    ALPHA_SCISSOR_THRESHOLD = 0.45;
}
