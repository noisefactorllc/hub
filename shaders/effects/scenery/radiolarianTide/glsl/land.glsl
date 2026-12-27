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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float spines;
uniform float swell;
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

// Fractured basalt benches rising out of a shallow tidal channel.
// Pass both surfaces to the same intersection solver.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(320.0,86.0))*0.084;
    float t = fract(time)*6.28318530718;
    float massif = fbm(p*0.571);
    float split = noise2(p*vec2(2.37,1.31)+vec2(massif));
    float chip = noise2(p*5.71);
    float rib = abs(split-0.5);
    float vein = smoothstep(0.027,0.113,rib);
    float bank = -p.x-1.73-0.247*p.y+1.23*(massif-0.45)+0.43*sin(p.y*1.57);
    float ridge = smoothstep(-0.41,2.43,bank)*smoothstep(-0.81,2.51,p.y);
    float spit = smoothstep(0.13,0.91,massif+0.23*split);
    float outcrop = exp(-sq((p.x-3.71)*0.831)-sq((p.y-3.19)*1.17));
    outcrop += 0.49*exp(-sq((p.x+0.49)*0.57)-sq((p.y-8.51)*1.23));
    outcrop += 0.419*exp(-sq((p.x+1.85)*1.39)-sq((p.y-1.46)*1.61));
    float rock = 0.19+massif+0.33*vein+0.39*chip;
    float slab = 0.19*floor(5.3*massif+2.1*split)+0.11*chip;
    float sea = 0.294*smoothstep(1.73,5.71,abs(p.x-0.47))+0.213*smoothstep(7.8,10.1,p.y);
    float stone = -0.479+0.39*massif+0.13*vein+0.07*chip+sea*(slab-0.19);
    stone += 0.23*smoothstep(-0.75,0.21,bank)+ridge*(1.21*slab+rock);
    stone -= 0.449*smoothstep(0.37,0.97,p.y*-1.0);
    stone += 0.973*outcrop*spit;
    stone = min(stone,3.94);
    vec2 eddy = vec2(cos(2.0*t),sin(2.0*t));
    float ripple = noise2(p*vec2(2.7,6.1)+0.9*eddy);
    float breakers = smoothstep(7.1,23.1,p.y);
    float wave = 0.065+(0.57+swell)*(0.012*sin(dot(p,vec2(0.9,4.1))+3.0*t)
       +0.0047*cos(dot(p,vec2(-4.1,9.5))+5.0*t)+0.006*ripple
       +breakers*(0.093*sin(p.y*2.71+0.82*sin(p.x)+6.0*t)+0.13*massif));
    return vec4(stone,wave,ripple,massif);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
