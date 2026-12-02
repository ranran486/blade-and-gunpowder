shader_type canvas_item;
render_mode unshaded;
varying vec4 vertex_tint;
void vertex() { vertex_tint = COLOR; }
void fragment() {
    // Preserve the web silhouette; blue-grey/50% remains legible on the field.
    COLOR = vec4(vec3(56.0, 94.0, 120.0) / 255.0,
                 texture(TEXTURE, UV).a * (128.0 / 255.0)) * vertex_tint;
}
