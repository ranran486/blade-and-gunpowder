shader_type canvas_item;
render_mode unshaded;
#include "res://fighter/dust_palette.gdshaderinc"
#include "res://fighter/steel_finish.gdshaderinc"
uniform bool recolor_cloth = true;
uniform vec4 ambient_tint : source_color = vec4(1.0);
uniform vec4 key_tint : source_color = vec4(1.0);
uniform vec2 light_position = vec2(320.0, 100.0);
uniform float light_radius = 400.0;
uniform float key_strength = 0.3;
uniform float flash_strength = 0.0;
varying vec4 vertex_tint;
varying vec2 world_point;
varying float facing_sign;
void vertex() {
    vertex_tint = COLOR;
    world_point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
    facing_sign = sign(MODEL_MATRIX[0][0]);
}
void fragment() {
    vec4 source = texture(TEXTURE, UV);
    vec3 base = recolor_cloth ? dust_cloth(source.rgb) : source.rgb;
    vec2 gradient = vec2(0.0);
    if (finish_strength > 0.0 && is_steel(source) > 0.5) {
        gradient.x = is_steel(texture(TEXTURE,UV+vec2(TEXTURE_PIXEL_SIZE.x,0.0)))-is_steel(texture(TEXTURE,UV-vec2(TEXTURE_PIXEL_SIZE.x,0.0)));
        gradient.y = is_steel(texture(TEXTURE,UV+vec2(0.0,TEXTURE_PIXEL_SIZE.y)))-is_steel(texture(TEXTURE,UV-vec2(0.0,TEXTURE_PIXEL_SIZE.y)));
    }
    base = finish_surface(source,base,gradient,world_point,light_position,facing_sign);
    float falloff = 1.0 - smoothstep(0.0, light_radius, distance(world_point, light_position));
    vec3 exposure = ambient_tint.rgb + key_tint.rgb * key_strength * falloff;
    float side = sign(light_position.x - world_point.x) * facing_sign;
    float edge = 1.0 - texture(TEXTURE, UV + vec2(side * TEXTURE_PIXEL_SIZE.x, 0.0)).a;
    vec3 bounce = key_tint.rgb * edge * falloff * key_strength * 0.17;
    // Preserve the original silhouette and texture detail; no added opaque rim.
    vec3 lit = base * exposure + bounce;
    lit = mix(lit, base * vec3(1.45, 1.58, 1.78), flash_strength * 0.65);
    COLOR = vec4(lit, source.a) * vertex_tint;
}
