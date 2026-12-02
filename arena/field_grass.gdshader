shader_type canvas_item;
render_mode unshaded;
uniform float clock = 0.0;
uniform float wind_strength = 1.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float flash_strength = 0.0;
uniform vec3 haze_left = vec3(0.57, 0.59, 0.64);
uniform vec3 haze_right = vec3(0.72, 0.59, 0.71);
uniform vec4 actor0 = vec4(0.0);
uniform vec4 actor1 = vec4(0.0);
varying float grass_height;
varying float grass_world_x;
varying float grass_haze;

float foot_bend(vec2 point, vec4 actor) {
    if (actor.y < 1.0) { return 0.0; }
    float reach = 1.0-smoothstep(4.0,28.0,abs(point.x-actor.x));
    float ground = 1.0-smoothstep(8.0,35.0,abs(point.y-actor.y));
    return sign(point.x-actor.x)*reach*ground*(1.4+abs(actor.z)*1.2+abs(actor.w)*0.8);
}

void vertex() {
    // Mesh color carries patch phase, vertex height, world x, and clump height.
    float phase = COLOR.r * 6.28318530718;
    float height = COLOR.g;
    grass_height = height;
    grass_world_x = COLOR.b;
    grass_haze = 0.55;
    float breeze = sin(clock * 6.28318530718 / 12.0 + phase) * 0.8
        + sin(clock * 6.28318530718 / 6.0 + phase * 1.4) * 0.2;
    vec2 root = vec2(VERTEX.x,VERTEX.y+height*COLOR.a*32.0);
    VERTEX.x += breeze * height * height * wind_strength * 1.25;
    VERTEX.x += (foot_bend(root,actor0)+foot_bend(root,actor1))*height*height*wind_strength;
    VERTEX = floor(VERTEX + vec2(0.5));
    COLOR = vec4(1.0);
}

void fragment() {
    vec4 native_grass = texture(TEXTURE, UV);
    vec3 ground_color = mix(haze_left, haze_right, clamp(grass_world_x, 0.0, 1.0));
    vec3 lit = mix(native_grass.rgb, ground_color, grass_haze) * tint.rgb;
    lit = mix(lit, vec3(0.76, 0.84, 0.98), flash_strength * 0.44);
    // Dissolve only the lowest source row into the stationary grass bed.
    COLOR = vec4(lit, native_grass.a * smoothstep(0.0, 0.12, grass_height));
}
