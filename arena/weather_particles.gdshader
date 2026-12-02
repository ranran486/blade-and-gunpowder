shader_type canvas_item;
render_mode unshaded;
uniform int weather_mode = 0;
uniform bool front_layer = false;
uniform float clock = 0.0;
uniform float flash_strength = 0.0;
uniform float light_x = 320.0;
uniform vec4 area = vec4(0.0,22.0,640.0,360.0);
uniform vec4 actor0 = vec4(0.0);
uniform vec4 actor1 = vec4(0.0);
varying float depth;
varying float opacity;
varying float shape;

vec2 disturbed(vec2 point, vec4 actor) {
    vec2 offset = point - (actor.xy + vec2(0.0,-25.0));
    float reach = 1.0 - smoothstep(8.0,65.0,length(offset));
    float movement = min(abs(actor.z),1.0);
    float cut = abs(actor.w);
    vec2 push = vec2(actor.z*9.0, -movement*3.0);
    push += vec2(sign(actor.w)*offset.y, -sign(actor.w)*offset.x)*cut*0.24;
    return point + push*reach;
}

void vertex() {
    float seed = COLOR.r;
    float seed2 = COLOR.g;
    depth = COLOR.b;
    shape = 0.0;
    vec2 size = vec2(1.0);
    vec2 center = vec2(0.0);
    opacity = 1.0;
    if (weather_mode == 0) {
        size = vec2(mix(0.7,1.5,depth),mix(6.0,15.0,depth));
        center = area.xy + vec2(mod(seed*(area.z+60.0)-clock*(28.0+depth*26.0),area.z+60.0)-30.0,
            mod(seed2*(area.w+40.0)+clock*(190.0+depth*155.0),area.w+40.0)-20.0);
        if (COLOR.a > 0.84) {
            shape = 1.0;
            float phase = fract(clock*1.7+seed*17.0);
            center = vec2(area.x+seed*area.z,278.0+seed2*area.w*0.27);
            size = vec2(4.0+phase*14.0,2.0+phase*5.0);
            opacity = (1.0-smoothstep(0.05,0.42,phase))*0.8;
        }
    } else if (weather_mode == 1) {
        size = vec2(depth > 0.72 ? 2.2 : 1.0);
        center = area.xy + vec2(mod(seed*(area.z+40.0)+clock*(5.0+depth*12.0)+sin(clock*0.7+seed*31.0)*9.0,area.z+40.0)-20.0,
            mod(seed2*(area.w+30.0)+clock*(12.0+depth*23.0),area.w+30.0)-15.0);
    } else if (weather_mode < 5) {
        float rate = weather_mode == 3 ? 15.0 : 6.0;
        size = vec2(weather_mode == 2 ? 3.0 : 1.0+depth*2.0,1.0);
        center = vec2(area.x+mod(seed*(area.z+30.0)+clock*(rate+depth*8.0),area.z+30.0)-15.0,
            195.0+seed2*110.0+sin(clock*0.7+seed*25.0)*5.0);
        if (weather_mode == 4) {
            center.x = light_x-125.0+seed*250.0+sin(clock*0.21+seed2*13.0)*12.0;
            center.y = 150.0+seed2*150.0+sin(clock*0.35+seed*13.0)*5.0;
        }
    } else if (weather_mode == 5) {
        center = vec2(area.x+mod(seed*(area.z+180.0)+clock*(2.0+depth*2.0),area.z+180.0)-90.0,
            286.0+seed2*58.0+sin(clock*0.3+seed*17.0)*3.0);
        size = vec2(100.0+depth*80.0,12.0+depth*15.0);
    } else {
        center = vec2(area.x+mod(seed*(area.z+80.0)+clock*(5.0+depth*8.0),area.z+80.0)-40.0,
            277.0+seed2*64.0+sin(clock*0.8+seed*22.0)*5.0);
        size = depth > 0.68 ? vec2(34.0+seed*20.0,9.0) : vec2(1.0,2.0);
    }
    center = disturbed(disturbed(center,actor0),actor1);
    vec2 local = (UV-vec2(0.5))*size;
    if (weather_mode == 0 && shape < 0.5) { local.x -= local.y*0.28; }
    VERTEX = floor(center+vec2(0.5))+local;
    COLOR = vec4(1.0);
}

void fragment() {
    if ((depth > 0.72) != front_layer) { discard; }
    vec3 tone = vec3(0.72,0.83,0.94);
    float alpha = 0.0;
    if (weather_mode == 0) {
        alpha = mix(0.14,0.34,depth)*(0.55+sin(UV.y*3.14159265)*0.45);
        if (shape > 0.5) {
            vec2 p = (UV-vec2(0.5))*2.0;
            float ring = 1.0-smoothstep(0.10,0.25,abs(length(p*vec2(1.0,1.6))-0.65));
            alpha = ring*0.34;
        }
    } else if (weather_mode == 1) {
        tone = vec3(0.91,0.96,1.0);
        alpha = mix(0.30,0.82,depth);
    } else if (weather_mode < 5) {
        tone = weather_mode == 4 ? vec3(1.0,0.87,0.62) : vec3(0.84,0.78,0.55);
        alpha = mix(0.15,0.39,depth);
    } else {
        float soft = 1.0-smoothstep(0.25,1.0,length((UV-vec2(0.5))*2.0));
        tone = vec3(0.80,0.87,0.93);
        alpha = weather_mode == 5 ? soft*0.075 : (depth > 0.68 ? soft*0.10 : 0.36);
    }
    tone = mix(tone,vec3(0.90,0.95,1.0),flash_strength*0.65);
    COLOR = vec4(tone,alpha*opacity);
}
