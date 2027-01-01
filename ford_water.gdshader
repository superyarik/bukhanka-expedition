// The water of both fords on a PC: lit, with the shadow of the van, clear where it is shallow, and it runs
// round the stones. Neither the screen nor its depth is read.
shader_type spatial;
render_mode depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://ford_water.gdshaderinc"

uniform sampler2D ripples : repeat_enable, filter_linear_mipmap_anisotropic; // RG the slope, B streaks
uniform sampler2D current : repeat_disable, filter_linear; // RG the speed downstream and across, 0.5 + 0.25 * v

uniform float snow = 0.0;                // lies on the bed too: then the water hides it

// Where the speeds differ, a pattern that only slides is soon pulled apart: two copies slide for CYCLE
// seconds each, half a cycle apart, and each one starts anew while only the other is seen.
// An hour, after which TIME starts anew, is a whole number of cycles.
const float CYCLE = 4.0;
const float CHOP = 0.50;      // how steep the waves are
const float CALM = 0.14;      // fewer white flecks away from the stones than on a phone: here the waves show the stream too

varying highp vec2 metres;

void vertex() {
    metres = (UV - vec2(0.0, 0.5)) * span;
    NORMAL = vec3(0.0, 1.0, 0.0); // the mesh of the stone ford has none
}

void fragment() {
    vec3 under = texture(bed, UV).rgb;
    vec2 pace = (texture(current, UV).rg - 0.5) * 4.0 * speed;
    // The copies do not change over everywhere at once, or the whole river would beat.
    float turn = (TIME + phase) / CYCLE + 0.4 * sin(metres.x * 0.11 + 2.0 * sin(metres.y * 0.3));
    float first = fract(turn);
    float second = fract(turn + 0.5);
    float seen = 1.0 - abs(2.0 * first - 1.0); // of the first copy; 0 where it starts anew
    highp vec2 a = metres - pace * first * CYCLE;
    highp vec2 b = metres - pace * second * CYCLE + vec2(2.1, 1.3);
    vec3 one = texture(ripples, a * SMALL).rgb + texture(ripples, a * LARGE).rgb - 1.0;
    vec3 two = texture(ripples, b * SMALL).rgb + texture(ripples, b * LARGE).rgb - 1.0;
    // Two patterns half and half are flatter than one: keep the height of the waves.
    vec3 waves = mix(two, one, seen) / sqrt(seen * seen + (1.0 - seen) * (1.0 - seen));
    vec2 tilt = waves.rg * CHOP * (0.55 + 0.3 * min(length(pace), 1.5) + under.g);
    vec3 up = normalize(vec3(-tilt.x, 1.0, -tilt.y)); // downstream is nearly +X at both fords
    NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
    float edge = under.b * EDGE;
    float white = white_water(waves.b - CALM, under.g, edge);
    float away = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
    float mirror = 0.04 + 0.96 * away * away * away * away * away;
    ALBEDO = mix(deep * 0.7 * (1.0 + dot(tilt, SHADE)), vec3(0.80), white);
    ROUGHNESS = mix(0.10, 0.8, white);
    SPECULAR = 0.5;
    ALPHA = clamp(max(max(mix(mix(0.35, 0.9, snow), 0.96, murk(under)), mirror), white) * smoothstep(0.0, 0.25, edge), 0.0, 1.0);
}
