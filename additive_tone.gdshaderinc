// For what is added to the picture (blend_add). The Compatibility renderer turns ALBEDO into linear light and back
// with two approximations, and the pair is not exact: it loses the faint end of a fall-off. These are the engine's
// own formulas.
vec3 to_linear(vec3 c) {
    return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

// The colour that comes out of the engine's two conversions as `wanted` (Newton's method).
vec3 added(vec3 wanted) {
    vec3 goal = pow((wanted + 0.055) / 1.055, vec3(2.4));
    vec3 colour = wanted + 0.03;
    for (int i = 0; i < 3; i++) {
        colour -= (to_linear(colour) - goal) / (colour * (colour * 0.915918033 + 1.364342222) + 0.012522878);
    }
    return colour;
}
