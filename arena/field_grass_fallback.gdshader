shader_type canvas_item;
render_mode unshaded;
uniform float clock = 0.0;
uniform float wind_strength = 1.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float flash_strength = 0.0;

void vertex() {
    // UV.y is height above the blade's own root. Root vertices never move.
    float breeze = sin(clock * 0.55 + UV.x) * 0.75
        + sin(clock * 0.29 + UV.x * 1.7) * 0.25;
    VERTEX.x += breeze * UV.y * UV.y * wind_strength * 1.4;
    VERTEX = floor(VERTEX + vec2(0.5));
}

void fragment() {
    COLOR.rgb *= tint.rgb;
    COLOR.rgb = mix(COLOR.rgb,vec3(0.76,0.84,0.98),flash_strength*0.44);
}
