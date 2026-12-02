shader_type canvas_item;
render_mode unshaded;
#include "res://fighter/dust_palette.gdshaderinc"
#include "res://fighter/steel_finish.gdshaderinc"
varying vec4 vertex_tint;
varying vec2 world_point;
varying float facing_sign;
void vertex() {
    vertex_tint = COLOR;
    world_point = (MODEL_MATRIX * vec4(VERTEX,0.0,1.0)).xy;
    facing_sign = sign(MODEL_MATRIX[0][0]);
}
void fragment() {
    vec4 source = texture(TEXTURE, UV);
    vec2 gradient = vec2(0.0);
    if (finish_strength > 0.0 && is_steel(source) > 0.5) {
        gradient.x = is_steel(texture(TEXTURE,UV+vec2(TEXTURE_PIXEL_SIZE.x,0.0)))-is_steel(texture(TEXTURE,UV-vec2(TEXTURE_PIXEL_SIZE.x,0.0)));
        gradient.y = is_steel(texture(TEXTURE,UV+vec2(0.0,TEXTURE_PIXEL_SIZE.y)))-is_steel(texture(TEXTURE,UV-vec2(0.0,TEXTURE_PIXEL_SIZE.y)));
    }
    vec3 base = finish_surface(source,dust_cloth(source.rgb),gradient,world_point,vec2(180.0,100.0),facing_sign);
    COLOR = vec4(base, source.a) * vertex_tint;
}
