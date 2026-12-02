// Replace only the five original blue cloth shades; never change alpha/UVs.
vec3 dust_cloth(vec3 rgb) {
    vec3 pixel = rgb * 255.0;
    if (distance(pixel, vec3(59.0,70.0,94.0)) < 0.9) return vec3(91.0,68.0,49.0)/255.0;
    if (distance(pixel, vec3(79.0,93.0,125.0)) < 0.9) return vec3(122.0,94.0,64.0)/255.0;
    if (distance(pixel, vec3(29.0,35.0,47.0)) < 0.9) return vec3(39.0,31.0,27.0)/255.0;
    if (distance(pixel, vec3(43.0,51.0,69.0)) < 0.9) return vec3(58.0,44.0,35.0)/255.0;
    if (distance(pixel, vec3(47.0,56.0,75.0)) < 0.9) return vec3(71.0,54.0,41.0)/255.0;
    return rgb;
}
