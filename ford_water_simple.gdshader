// The water of both fords on phones and in browsers: one opaque pass, no light and no shadow is asked for.
// The day, the sun and the sky are uniforms that graphics_lighting.gd hands over when they change.
// In GL Compatibility ALBEDO and source_color are sRGB: the colours are mixed as they are seen.
shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled;
#include "res://ford_water.gdshaderinc"

uniform sampler2D ripples : repeat_enable, filter_linear_mipmap; // RG the slope, B streaks
uniform vec3 daylight = vec3(1.05);      // what falls on level ground, in sRGB
uniform vec3 sky_low : source_color = vec3(0.66, 0.73, 0.75);
uniform vec3 sky_high : source_color = vec3(0.34, 0.5, 0.62);
uniform vec3 sun_way = vec3(0.48, 0.8, 0.36); // to the sun
uniform vec3 sun_light = vec3(0.9);      // of the glints, linear: the moon makes next to none
// The headlights of the van as one lamp, black by day: otherwise the beam would end at the bank.
uniform vec3 lamp_light = vec3(0.0);     // linear
uniform vec4 lamp_at = vec4(0.0);        // the place, w: 1 / reach
uniform vec4 lamp_way = vec4(0.0, 0.0, 1.0, 0.9); // the direction, w: the cosine at the rim of the beam

// Tiles a second for one metre a second. TIME starts anew after an hour: with the speeds of ford_visuals.gd
// that is a whole number of tiles, as every wrap of fract() is, so the pattern never jumps.
const float SMALL_RATE = 0.20;
const float LARGE_RATE = 0.06;
const float CHOP = 0.55;      // how steep the waves are

varying highp vec4 drift;     // the places on the small and the large pattern
varying highp vec3 world;

void vertex() {
    vec2 metres = (UV - vec2(0.0, 0.5)) * span;
    float way = (TIME + phase) * speed;
    drift = vec4(metres * SMALL - vec2(fract(way * SMALL_RATE), 0.0), metres * LARGE - vec2(fract(way * LARGE_RATE), 0.0));
    world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// What the lamp throws on the water, with the fall-off of the engine's spot light.
vec3 headlight(vec3 up) {
    vec3 to_lamp = lamp_at.xyz - world;
    float away = length(to_lamp);
    to_lamp /= away;
    float rim = clamp((1.0 - dot(-to_lamp, lamp_way.xyz)) / (1.0 - lamp_way.w), 0.0, 1.0);
    float near = clamp(1.0 - pow(away * lamp_at.w, 4.0), 0.0, 1.0);
    // The murky water shines a little of itself, whatever the angle.
    return lamp_light * (1.0 - rim * rim) * near * near / away * (0.12 + max(dot(up, to_lamp), 0.0));
}

void fragment() {
    vec3 under = texture(bed, UV).rgb;
    vec3 waves = texture(ripples, drift.xy).rgb + texture(ripples, drift.zw).rgb - 1.0;
    vec2 tilt = waves.rg * CHOP * (0.7 + under.g);
    vec3 up = normalize(vec3(-tilt.x, 1.0, -tilt.y)); // downstream is nearly +X at both fords
    vec3 eye = normalize(CAMERA_POSITION_WORLD - world);
    float facing = clamp(dot(up, eye), 0.0, 1.0);
    vec3 mirrored = reflect(-eye, up);
    vec3 sky = mix(sky_low, sky_high, clamp(mirrored.y * 1.4, 0.0, 1.0));
    float away = 1.0 - facing;
    float mirror = 0.06 + 0.94 * away * away * away * away * away;
    vec3 falls = daylight;
    if (lamp_light.r > 0.0) { // a branch on a uniform: the day pays nothing for it
        falls = pow(pow(falls, vec3(2.2)) + headlight(up), vec3(1.0 / 2.2)); // light adds up in linear
    }
    vec3 body = mix(shallow, deep, murk(under)) * (1.0 + dot(tilt, SHADE)) * falls;
    float glint = pow(clamp(dot(mirrored, sun_way), 0.0, 1.0), 90.0);
    float white = white_water(waves.b, under.g, under.b * EDGE);
    // By day the factor is 1. A moon makes foam grey; the beam of a lamp makes it white again.
    vec3 foam = vec3(0.80) * falls * min(falls.g + 0.4, 1.0);
    ALBEDO = mix(mix(body, sky, mirror) + sun_light * glint, foam, white);
}
