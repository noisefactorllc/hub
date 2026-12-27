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
uniform float fan;
uniform float sunrise;
uniform float luster;
uniform float chop;
uniform float salinity;
uniform float motes;
uniform float focus;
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

float sq(float a) { return a*a; }

// The channel winds between outcrops. The crust thickens around their feet.
vec4 draw(vec2 pixel) {
    vec2 p = (floor(pixel)-vec2(320.0,128.0))/32.0;
    float distanceToSide = abs(p.x-0.23*p.y-0.38*sin(1.51*p.y));
    float nearStone = min(length((p-vec2(-3.28,1.51))*vec2(0.87,0.67)),length((p-vec2(5.81,6.16))*vec2(0.78,0.68)));
    float island = 1.0-smoothstep(1.01,2.36,nearStone);
    float shelf = noise2(p*vec2(0.64,1.61)+vec2(3.8,5.5));
    float seed = fbm(p*vec2(1.87,2.43)+vec2(11.8,2.6));
    float air = noise2(p*19.6);
    float border = smoothstep(0.33,2.59,distanceToSide);
    float level = 0.62*shelf+0.41*seed+0.042*(air-0.5)+0.112*border+0.35*island+0.081*salinity;
    float lip = smoothstep(0.786,0.937,level);
    float base = smoothstep(0.676,0.748,level);
    float scale = 0.6+1.02*island+0.41*border;
    float grains = 0.71*seed+0.23*air+0.06*hashCell(ivec2(floor(pixel)));
    float h = -0.043+base*(0.061+0.038*(grains-0.5))+lip*scale*(0.052+0.091*sq(grains));
    float edge = min(min(pixel.x,pixel.y),min(640.0-pixel.x,704.0-pixel.y));
    h -= 0.62*(1.0-smoothstep(0.0,71.0,edge));
    return vec4(h,grains,seed,lip);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
