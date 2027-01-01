// A puff of dust or of exhaust: a soft sprite that faces the camera, drifts, grows and thins out.
// vehicle_fx.gd writes an instance once, when its puff is born; `now` moves them all. Unshaded: the colours
// are mixed in sRGB, as in the water of a phone.
shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_disabled, skip_vertex_transform;

uniform highp float now = 0.0;  // seconds, on the clock of the births
uniform float life = 1.0;       // seconds
uniform float drag = 2.0;       // how fast the air stops a puff, a second
uniform float rise = 0.3;       // metres a second
uniform float grow = 4.0;       // how fast a puff gets its size, a second
uniform float wide = 0.3;       // the largest radius of a puff, as a share of its distance
uniform vec3 day = vec3(1.0);   // the light of the day, of the night and of the snow
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;

const float BORN = 0.45;  // the size of a puff at its birth, as a share of its last one
const float FLAT = 0.6;   // its height, as a share of its width
const float FRESH = 0.07; // seconds until it has its full strength
const float NEAR = 3.4;   // metres from the camera: closer than this a puff is not drawn
const float CLEAR = 4.8;  // and from here on it has its full strength
const float GROUND = 0.3; // metres: so softly a puff ends at the ground

varying vec2 disc;        // the place on the puff, 1 at its rim
varying vec2 lump;        // and on the picture that breaks it up
varying float over;       // metres over the ground
varying vec4 tint;

void vertex() {
    // The matrix of an instance holds no axes but numbers:
    // (birth, last radius, metres from the place down to the ground), velocity, (x and z of the normal of the ground, 0), place.
    vec3 born = MODEL_MATRIX[0].xyz;
    vec2 slope = MODEL_MATRIX[2].xy;
    float t = now - born.x;
    float still = clamp(1.0 - t / life, 0.0, 1.0);
    vec3 way = MODEL_MATRIX[1].xyz * ((1.0 - exp(-drag * t)) / drag) + vec3(0.0, rise * t, 0.0);
    vec3 middle = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + way, 1.0)).xyz;
    vec2 corner = VERTEX.xy * min(born.y * mix(1.0, BORN, exp(-grow * t)), -middle.z * wide) * vec2(1.0, FLAT);
    vec3 off = way + INV_VIEW_MATRIX[0].xyz * corner.x + INV_VIEW_MATRIX[1].xyz * corner.y;
    over = dot(off, vec3(slope.x, sqrt(max(1.0 - dot(slope, slope), 0.0)), slope.y)) + born.z;
    disc = VERTEX.xy;
    lump = VERTEX.xy * 0.17 + fract(born.x * vec2(7.31, 3.77)) + vec2(0.0, -0.05 * t);
    tint = COLOR;
    tint.a *= smoothstep(0.0, FRESH, t) * still * (2.0 - still) * smoothstep(NEAR, CLEAR, -middle.z);
    // A dead puff, and one at the lens, is put behind the camera.
    VERTEX = still > 0.0 && -middle.z > NEAR ? middle + vec3(corner, 0.0) : vec3(0.0, 0.0, 1.0);
}

void fragment() {
    float body = 1.0 - dot(disc, disc) - 0.6 * texture(grain, lump).r;
    ALPHA = tint.a * smoothstep(0.0, 0.8, body) * smoothstep(0.0, GROUND, over);
    ALBEDO = min(tint.rgb * day * (0.93 + 0.17 * disc.y), vec3(1.0)); // lit from above
}
