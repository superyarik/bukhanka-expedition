// The soft layers of the low haze on a PC (atmosphere_fx.gd): a few flat sheets over one another. Neither
// the screen nor its depth is read: a vertex knows how high it lies over the real ground, and the sheet
// is gone before it touches it.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 tint : source_color;  // the engine lays its fog over it, as over everything
uniform float thick = 0.0;         // of one sheet, looked at from straight above
uniform vec3 van = vec3(0.0);      // the haze parts round the van
uniform vec3 tow = vec3(0.0);      // and round its trailer
uniform float parted = 1.0;        // less for a van in flight

const float TURN = 6.2831853 / 3600.0; // TIME starts anew after an hour: whole turns until then
const float SINK = 0.55;           // metres over the ground within which a sheet fades away
const float MOST = 0.35;           // no sheet hides more than this

varying float cloud;               // 0..1, how much lies here
varying float over;                // metres over the ground
varying highp vec3 world;

void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    over = UV.y;
    vec2 p = world.xz + world.y * vec2(7.0, 4.0); // the sheets are not copies of each other
    float a = sin(p.x * 0.13 + p.y * 0.06 - TIME * TURN * 120.0) * sin(p.y * 0.19 - p.x * 0.05 + TIME * TURN * 45.0);
    float b = sin(p.x * 0.31 - p.y * 0.17 - TIME * TURN * 190.0) * sin(p.y * 0.37 + p.x * 0.11 + TIME * TURN * 80.0);
    cloud = smoothstep(-0.55, 0.75, a + 0.5 * b) * UV.x; // UV.x: 0 at the rim of the patch
}

void fragment() {
    vec3 to_eye = CAMERA_POSITION_WORLD - world;
    float away = length(to_eye);
    float above = abs(to_eye.y);
    // The flatter the look, the longer its way through the haze; near the height of the eye a sheet
    // would be a line, so it goes before that.
    float lies = thick * cloud * smoothstep(0.0, SINK, over) / (above / away + 0.08);
    float seen = (1.0 - exp(-lies)) * smoothstep(0.15, 0.8, above) * smoothstep(5.0, 16.0, away);
    vec2 line = tow.xz - van.xz;
    vec2 from_van = world.xz - van.xz;
    from_van -= line * clamp(dot(from_van, line) / max(dot(line, line), 0.01), 0.0, 1.0);
    ALBEDO = tint;
    ALPHA = min(seen, MOST) * mix(1.0, smoothstep(2.4, 7.0, length(from_van)), parted);
}
