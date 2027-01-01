// What both looks of the fords share (ford_visuals.gd sets the uniforms, tools/bake_fords.gd paints the maps).
// UV: x the share of the length, growing downstream, y from bank to bank.
uniform sampler2D bed : repeat_disable, filter_linear;  // R depth, G white water, B the way to the edge
uniform vec2 span = vec2(144.0, 14.6);   // metres downstream and across
uniform vec2 depths = vec2(2.1, -0.1);   // R to metres: times x plus y
uniform float speed = 1.0;               // metres a second
uniform float phase = 0.0;               // seconds
uniform vec3 shallow : source_color = vec3(0.5);
uniform vec3 deep : source_color = vec3(0.1, 0.2, 0.25);

const float EDGE = 1.5;       // metres at the top of B
const float MURK = 3.2;       // per metre: a third of a metre hides two thirds of the bed
const float SHORE = 0.35;     // the strip ends over ground still under water: there it is drawn as a shore this steep
const vec2 SHADE = vec2(0.55, 0.3); // how much lighter and darker the flanks of the waves are, seen from above
// The two patterns: tiles in metres, longer downstream than across; the large one is turned over.
const vec2 SMALL = vec2(1.0 / 5.0, 1.0 / 2.5);
const vec2 LARGE = vec2(1.0 / 12.5, -1.0 / 7.0);

// The share of the bed that the water hides. under: what the bed map holds.
float murk(vec3 under) {
    return 1.0 - exp(-MURK * clamp(under.r * depths.x + depths.y, 0.0, under.b * EDGE * SHORE));
}

// White water, 0..1. streaks: both patterns added, about 0 with a spread of 0.3. rough: G of the bed.
// edge: metres to the edge of the water.
float white_water(float streaks, float rough, float edge) {
    float bank = 1.0 - smoothstep(0.0, 0.22, edge + streaks * 0.3);
    float flecks = smoothstep(0.66, 1.0, streaks + rough * 0.8);
    return max(bank * 0.55, flecks * (0.38 + 0.62 * rough));
}
