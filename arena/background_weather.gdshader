shader_type canvas_item;
render_mode unshaded;
uniform float flash_strength = 0.0;
void fragment() {
    // Keep the entire ground/sky image fixed; wind belongs to rooted grass.
    vec4 source = texture(TEXTURE, UV);
    source.rgb = mix(source.rgb, vec3(0.76, 0.84, 0.98), flash_strength * 0.44);
    COLOR = source;
}
