#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float sundial;
uniform float moon;
uniform float brine;
uniform float polish;
uniform float encounter;
uniform float exposureLevel;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float phase() { return 6.28318530718*fract(time); }

// A soft intersection of the cap and a radial skirt of rubble.
// Wind and erosion displace the contour before the slope is evaluated.
vec4 draw(vec2 pixel) {
    float v = (pixel.y-0.5)/128.0;
    float a = (pixel.x/2048.0-0.5)*2.44+0.39;
    float az = a+0.024*sin(phase()+0.7)*sin(a)/(v+0.51);
    vec2 p = vec2(az,v);
    float chip = fbm(p*vec2(57.0,49.0));
    float flute = fbm(p*vec2(114.0,13.0)+vec2(chip*0.41));
    float fine = noise2(p*vec2(293.0,91.0));
    float cut = 1.0-abs(2.0*flute-1.0);
    float warp = 0.007*(chip-0.5)+0.009*(flute-0.5)+0.004*(fine-0.5);
    float base = noise2(p*vec2(5.71,9.31));
    float flank = 0.029*base+0.026*chip;
    float u = az-1.041+0.079*(v-0.441);
    vec2 shape = vec2(u,(v-0.453)*0.69);
    float a1 = length(shape)-0.088;
    float a2 = length(vec2(az-0.951,0.73*(v-0.571)))-0.026;
    float a3 = length(vec2(az+0.294,0.53*(v-0.47)))-0.086;
    float a4 = length(vec2(az+0.241,0.61*(v-0.72)))-0.059;
    float foot = min(min(a1,a2),min(a3,a4));
    float ridge = 0.321+(0.73-base)*0.231+0.241*abs(v-0.89);
    float fall = min(foot,ridge)+warp+0.003*(1.0-cut);
    float wall = 1.0-smoothstep(-0.014,0.019,fall);
    float toe = max(0.0,1.0-3.84*max(0.0,fall));
    float crown = 0.126;
    if (foot>ridge) { crown = 0.044+0.021*base; }
    if (a2<=a1 && a2<=ridge) { crown *= 0.68; }
    if (min(a3,a4)<min(a1,a2)) { crown *= 0.67; }
    float dome = smoothstep(0.0,0.313,v);
    float plateau = crown+0.011*(chip-0.5)+0.004*(fine-0.5);
    float ribs = noise2(vec2(52.0*u/(1.0+2.8*max(0.0,fall)),v*3.71));
    float cone = toe*toe*(0.088+0.062*(ribs-0.5)+0.011*(flute-0.5));
    float leftBank = 1.0-smoothstep(-0.117,0.04,az);
    plateau = mix(plateau,0.081+0.005*(chip-0.5)+0.001*(fine-0.5),leftBank);
    cone *= 1.0-0.39*leftBank;
    float h = mix(cone,plateau,wall)*dome;
    h += (0.005*(flute-0.5)+0.002*(cut-0.5)+0.001*(fine-0.5))*toe*(1.0-wall);
    h += smoothstep(0.67,0.91,v)*flank*(0.68-0.257*leftBank);
    h += mix(-0.025,0.008,smoothstep(0.0,0.33,v));
    float bank = 0.71+0.26*chip+0.13*cut+0.28*(fine-0.5);
    return vec4(h,bank,flute,wall);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
