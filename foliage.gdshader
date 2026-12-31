// The trees of a phone and of the browser, near and far: opaque, no texture, everything at the vertices.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_disabled;
#include "res://foliage.gdshaderinc"

void vertex() {
    // MODEL_MATRIX holds the transform of the instance: its last column is the foot of the tree.
    highp float away = distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz);
    float in_ = 0.0;
    if (other_level(UV2.x, away)) {
        // All vertices in one point behind the camera: no triangle is left to draw.
        VERTEX = vec3(0.0);
        MODELVIEW_MATRIX[3] = vec4(0.0, 0.0, 1.0, 1.0);
    } else if (UV2.x > -0.5) {
        in_ = drawn_in(away);
        VERTEX = near_place(VERTEX, UV, UV2.x, INSTANCE_CUSTOM.a, mat3(MODEL_MATRIX), away, TIME);
        if (COLOR.a > 0.0) {
            NORMAL = drawn_in_normal(NORMAL, VERTEX, in_);
            VERTEX.xz *= 1.0 - 0.9 * parted(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz, length(MODEL_MATRIX[1].xyz));
        }
    }
    COLOR.rgb = snowed(summer_tone(COLOR, INSTANCE_CUSTOM.rgb, in_), UV2.y);
}

void fragment() {
    ALBEDO = COLOR.rgb;
    ROUGHNESS = 0.94;
}
