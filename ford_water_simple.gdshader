// The water of both fords on phones and in browsers: one opaque pass, no light and no shadow is asked for.
// The day, the sun and the sky are uniforms that graphics_lighting.gd hands over when they change.
shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled;
#include "res://ford_water.gdshaderinc"

uniform sampler2D ripples : repeat_enable, filter_linear_mipmap; // RG the slope, B streaks
uniform vec3 daylight = vec3(1.1);       // what falls on level ground, linear
uniform vec3 sky_low : source_color = vec3(0.66, 0.73, 0.75);
uniform vec3 sky_high : source_color = vec3(0.34, 0.5, 0.62);
uniform vec3 sun_way = vec3(0.48, 0.8, 0.36); // to the sun
uniform vec3 sun_light = vec3(0.9);      // linear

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
    float mirror = 0.03 + 0.97 * away * away * away * away * away;
    vec3 body = mix(shallow, deep, murk(under.r * depths.x + depths.y)) * daylight;
    float glint = pow(clamp(dot(mirrored, sun_way), 0.0, 1.0), 90.0);
    float white = white_water(waves.b, under.g, under.b * EDGE);
    ALBEDO = mix(mix(body, sky, mirror) + sun_light * glint, vec3(0.80) * daylight, white);
}
