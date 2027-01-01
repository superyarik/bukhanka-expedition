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
const float ARC = 0.56;       // how much of a ring its wave takes, as a part of the way ahead

varying vec2 disc;            // the place on the ring, 1 at its rim: x aside, y ahead of the wheel
varying vec2 banks;           // metres to the two banks
varying flat vec4 wave;       // its strength, where ahead it stands highest, how far it is an arc, how far it has one crest only

void vertex() {
    // The matrix of an instance holds no axes but numbers:
    // (birth, both banks), (velocity of the wheel, 0), (way of the stream, its speed), place.
    vec3 born = MODEL_MATRIX[0].xyz;
    vec2 run = MODEL_MATRIX[1].xy;
    vec3 stream = MODEL_MATRIX[2].xyz;
    float age = (now - born.x) / LIFE;
    float still = clamp(1.0 - age, 0.0, 1.0);
    float pace = length(run);
    vec2 ahead = pace > 0.01 ? run / pace : vec2(0.0, 1.0);
    // Rings in a row are the wake: only where they meet does a wave stand, as at the bow of a boat.
    float bow = min(SPREAD / max(pace, 0.01), 0.8);
    wave = vec4(smoothstep(0.0, 0.08, age) * smoothstep(0.0, 0.7, still), bow, smoothstep(0.2, 0.8, pace), smoothstep(2.0, 5.0, pace));
    wave.x *= mix(0.5, 1.0, wave.z); // a whole circle, of a wheel that enters or starts slowly, is a low one
    // Each half of the mesh is drawn round its side of the ring, only as far as there is a wave.
    vec2 arc = wave.z < 1.0 ? vec2(0.0, PI) : acos(vec2(min(bow + ARC, 1.0), bow - ARC));
    float angle = mix(arc.x, arc.y, VERTEX.y);
    float inside = wave.z < 1.0 ? 0.0 : mix(0.15, 0.52, wave.w);
    disc = vec2(VERTEX.x * sin(angle), cos(angle)) * (VERTEX.z > 0.5 ? 1.0 / cos((arc.y - arc.x) * 0.25) : inside);
    float size = mix(SIZE.y + SWELL * smoothstep(2.0, 6.0, pace), SIZE.x, still * sqrt(still)) / CREST;
    vec2 off = (ahead * disc.y + vec2(ahead.y, -ahead.x) * disc.x) * size;
    banks = born.yz + vec2(1.0, -1.0) * dot(off, vec2(-stream.y, stream.x));
    vec3 world = MODEL_MATRIX[3].xyz;
    world.xz += off + stream.xy * stream.z * CARRIED * age * LIFE;
    // A dead ring is put behind the camera.
    VERTEX = age < 1.0 ? (VIEW_MATRIX * vec4(world, 1.0)).xyz : vec3(0.0, 0.0, 1.0);
}

float hump(float x) {
    float low = max(1.0 - x * x, 0.0);
    return low * low;
}

void fragment() {
    float far = length(disc);
    float second = 0.5 - 0.5 * wave.w;
    float crest = hump((far - CREST) * 7.0) + second * hump((far - 0.48) * 7.0);
    float trough = hump((far - 0.66) * 7.0) + second * hump((far - 0.30) * 7.0);
    float here = wave.x * mix(1.0, hump((disc.y / max(far, 0.01) - wave.y) / ARC), wave.z);
    here *= smoothstep(0.0, 0.35, min(banks.x, banks.y)); // none on the dry bank
    vec2 seen = vec2(crest * 0.9, trough * 0.7) * here;
    // Dimmer at night, by the measure of the foam on the water.
    vec3 light = mix(sky_low, vec3(0.90) * daylight * min(daylight.g + 0.4, 1.0), 0.6);
    vec3 dark = vec3(0.09, 0.16, 0.16) * daylight;
    ALPHA = seen.x + seen.y;
    ALBEDO = mix(dark, light, seen.x / max(ALPHA, 0.001));
}
