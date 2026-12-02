// Authored steel colors only. Skin, cloth, transparency and blade geometry stay intact.
uniform float finish_strength : hint_range(0.0, 1.0) = 1.0;

float is_steel(vec4 pixel) {
    vec3 rgb = pixel.rgb * 255.0;
    return pixel.a > 0.99 && (distance(rgb, vec3(208.0,205.0,205.0)) < 0.9 ||
           distance(rgb, vec3(168.0)) < 0.9) ? 1.0 : 0.0;
}

vec3 finish_surface(vec4 source, vec3 base, vec2 gradient, vec2 world, vec2 light, float facing) {
    if (finish_strength <= 0.0 || source.a <= 0.0) { return base; }
    if (is_steel(source) > 0.5) {
        // The source's steel boundary gives the actual drawn blade normal,
        // including baked draw/evade poses, without a second blade transform.
        vec2 n = vec2(-gradient.x*facing,-gradient.y);
        n = length(n) > 0.1 ? normalize(n) : vec2(0.0,-1.0);
        vec2 toward_light = normalize(light-world+vec2(0.001));
        float glancing = pow(max(0.0,dot(n,toward_light)),8.0);
        float narrow_band = pow(0.5+0.5*cos(dot(world,vec2(0.095,0.035))),18.0);
        float bright_face = step(0.75,source.r);
        vec3 steel = base*mix(0.79,0.98,bright_face);
        steel += vec3(0.84,0.91,1.0)*glancing*narrow_band*0.24;
        return mix(base,steel,finish_strength);
    }
    // Keep the native arc alpha and shape. A cooler, quieter trailing edge
    // leaves the steel/contact core readable instead of adding a white slab.
    float spread = max(source.r,max(source.g,source.b))-min(source.r,min(source.g,source.b));
    if (source.a < 0.99 && source.r > 0.9 && spread < 0.04) {
        vec3 arc = base*vec3(0.91,0.96,1.0)*(0.88+source.a*0.14);
        return mix(base,arc,finish_strength);
    }
    return base;
}
