// A wave that a wheel leaves on the water: a ring that grows, goes with the stream and dies away.
// ford_visuals.gd writes an instance once, when its ring is born; `now` moves them all. Unshaded, as the
// water of a phone: the colours are mixed in sRGB.
shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_disabled, skip_vertex_transform;

uniform highp float now = 0.0;           // seconds, on the clock of the births
uniform vec3 daylight = vec3(1.05);      // as the water has it (ford_water_simple.gdshader)
uniform vec3 sky_low : source_color = vec3(0.66, 0.73, 0.75);

const float LIFE = 1.2;       // seconds, WAVE_LIFE of ford_visuals.gd
const vec2 SIZE = vec2(0.35, 1.8); // metres from the middle to the crest, at the birth and at the end
const float SWELL = 0.4;      // more at speed: the waves must come out from under the foam of the spray
const float SPREAD = 1.2;     // metres a second: how fast a ring grows
const float CARRIED = 0.2;    // of the speed of the stream: with all of it the wake would lie on one side of the van
const float CREST = 0.84;     // where the crest stands on the way from the middle to the rim

varying vec2 disc;            // the place on the ring, 1 at its rim
varying vec2 banks;           // metres to the two banks
varying flat vec3 bow;        // xy the way of the wheel, z where on the ring its wave stands highest, -1..1
varying flat vec2 strength;   // x of the whole ring, y how much of it only towards the bow

void vertex() {
    // The matrix of an instance holds no axes but numbers:
    // (birth, both banks), (velocity of the wheel, 0), (way of the stream, its speed), place.
    vec3 born = MODEL_MATRIX[0].xyz;
    vec2 run = MODEL_MATRIX[1].xy;
    vec3 stream = MODEL_MATRIX[2].xyz;
    float age = (now - born.x) / LIFE;
    float pace = length(run);
    float still = clamp(1.0 - age, 0.0, 1.0);
    bow = vec3(run / max(pace, 0.01), min(SPREAD / max(pace, 0.01), 0.8));
    strength = vec2(smoothstep(0.0, 0.08, age) * smoothstep(0.0, 0.7, still), smoothstep(0.3, 1.2, pace));
    disc = VERTEX.xz;
    // The side without a wave is not drawn.
    disc -= bow.xy * min(dot(disc, bow.xy) - bow.z + 0.8, 0.0) * step(1.2, pace);
    vec2 out_there = disc * mix(SIZE.y + SWELL * smoothstep(2.0, 6.0, pace), SIZE.x, still * sqrt(still)) / CREST;
    banks = born.yz + vec2(1.0, -1.0) * dot(out_there, vec2(-stream.y, stream.x));
    vec3 world = MODEL_MATRIX[3].xyz;
    world.xz += out_there + stream.xy * stream.z * CARRIED * age * LIFE;
    // A dead ring is put behind the camera.
    VERTEX = age < 1.0 ? (VIEW_MATRIX * vec4(world, 1.0)).xyz : vec3(0.0, 0.0, 1.0);
}

float hump(float x) {
    float low = max(1.0 - x * x, 0.0);
    return low * low;
}

void fragment() {
    float far = length(disc);
    // Rings in a row are the wake: only where they meet does a wave stand, as behind a boat.
    float side = mix(1.0, hump((dot(disc, bow.xy) / max(far, 0.01) - bow.z) * 1.25), strength.y);
    float crest = hump((far - CREST) * 7.0) + 0.5 * hump((far - 0.48) * 7.0);
    float trough = hump((far - 0.66) * 7.0) + 0.5 * hump((far - 0.30) * 7.0);
    float shore = smoothstep(0.0, 0.35, min(banks.x, banks.y));
    vec2 seen = vec2(crest * 0.9, trough * 0.7) * side * strength.x * shore;
    vec3 light = mix(sky_low, vec3(0.90) * daylight * min(daylight.g + 0.4, 1.0), 0.6); // dimmer at night, as the foam of the water
    vec3 dark = vec3(0.09, 0.16, 0.16) * daylight;
    ALPHA = seen.x + seen.y;
    ALBEDO = mix(dark, light, seen.x / max(ALPHA, 0.001));
}
