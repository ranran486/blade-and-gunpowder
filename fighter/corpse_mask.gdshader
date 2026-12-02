shader_type canvas_item;
render_mode unshaded;
#include "res://fighter/dust_palette.gdshaderinc"
varying vec4 vertex_tint;
uniform sampler2D part_mask : filter_nearest, repeat_disable;
uniform vec4 atlas_rect = vec4(0.0,0.0,1.0,1.0);
uniform vec2 mask_extent = vec2(1.0);
uniform bool whole = true;
uniform float wetness = 0.0;
uniform vec2 wound_uv = vec2(0.5,0.0);
void vertex() { vertex_tint = COLOR; }
void fragment() {
    vec2 local_uv = (UV-atlas_rect.xy)/atlas_rect.zw;
    vec4 mask = texture(part_mask,local_uv*mask_extent);
    vec4 pixel_color = texture(TEXTURE,UV);
    pixel_color.rgb = dust_cloth(pixel_color.rgb);
    pixel_color *= vertex_tint;
    if (!whole) {
        pixel_color.a *= mask.r;
        pixel_color.rgb = mix(pixel_color.rgb,vec3(0.30,0.075,0.09),mask.g);
        pixel_color.rgb = mix(pixel_color.rgb,vec3(0.63,0.22,0.21),mask.b*0.65);
    }
    float stain = (1.0-smoothstep(0.0,0.28,distance(local_uv,wound_uv)))*wetness;
    pixel_color.rgb = mix(pixel_color.rgb,vec3(0.40,0.055,0.075),stain);
    COLOR = pixel_color;
}
