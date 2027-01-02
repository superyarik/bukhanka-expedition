// The colour of lying snow, from the hollows to the crests: the ground and the trees share it.
const vec3 SNOW_LOW = vec3(0.66, 0.74, 0.78);
const vec3 SNOW_HIGH = vec3(0.92, 0.96, 0.98);

// What `upward` (1 on flat ground, 0 on a wall) becomes where the snow slides off steep rock: there the walls stay bare.
float snow_held(float upward) {
    return upward - 6.0 * (1.0 - smoothstep(0.35, 0.70, upward));
}
