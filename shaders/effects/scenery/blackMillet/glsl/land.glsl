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
uniform float wind;
uniform float ember;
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

float bell(float x) { return exp(-x*x); }

float heave(vec2 p) {
    return 0.071*sin(0.64*p.x+0.43*p.y)+0.19*smoothstep(1.67,7.32,p.y)*(0.31+sin(p.x*0.81+0.13*p.y));
}

// A charred bed of cracked clinker and wind-combed ash. Store height
// separately from the amount of heat in the cracks.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(320.0,83.0))/58.0;
    float clast = fbm(p*5.1);
    float grit = noise2(p*67.0);
    vec2 q = p*5.11+vec2(1.73*clast);
    float plate = abs(noise2(q)-0.471);
    float seam = bell(plate*53.0)*smoothstep(0.61,0.86,noise2(p*7.73));
    float rise = 0.076*clast+0.023*grit+0.117*plate;
    return vec4(heave(p)+rise-0.061,clast,grit,seam);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
