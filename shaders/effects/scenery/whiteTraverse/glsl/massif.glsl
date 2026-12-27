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
uniform float arc;
uniform float drift;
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

// Perspective height chart for the range beyond the cave. Carve
// snowfields between split ridges, with striations running downhill.
float crest(vec2 p, vec2 center, float h, float slope, float lean) {
    vec2 q = p-center;
    float chain = abs(q.x+q.y*lean);
    float deep = abs(q.y-0.37*q.x);
    return h-slope*(0.819*chain+0.541*deep+0.26*length(q));
}
vec4 draw(vec2 pixel) {
    float x = (pixel.x-448.0)/349.125;
    float z = 21.0+pixel.y*0.4764;
    vec2 p = vec2(x,z*0.0091);
    float grit = noise2(p*211.3);
    float crags = fbm(p*vec2(47.1,19.7));
    float banks = fbm(p*vec2(7.93,3.41)+vec2(11.7));
    vec2 q = p+vec2(0.087*(banks-0.511)+0.033*(crags-0.481),0.057*(crags-0.39));
    float h = crest(q,vec2(0.317,0.937),0.251,0.779,0.437);
    h = max(h,crest(q,vec2(0.071,0.751),0.171,0.741,-0.673));
    h = max(h,crest(q,vec2(0.761,1.13),0.197,0.673,0.871));
    h = max(h,crest(q,vec2(-0.411,1.211),0.191,0.619,0.371));
    h = max(h,crest(q,vec2(0.971,0.707),0.183,0.619,-0.321));
    h = max(h,crest(q,vec2(0.57,0.491),0.091,0.341,0.471));
    h = max(h,crest(q,vec2(-0.137,0.541),0.109,0.471,0.741));
    h = max(h,0.17-0.77*abs(p.y-1.391)-0.217*abs(banks-0.473));
    float flute = abs(fbm(vec2(q.x+q.y*0.331,q.y)*vec2(51.1,13.1))-0.471);
    float v = h+0.067*(banks-0.471)+0.029*(crags-0.447)-0.027*flute+0.0041*(grit-0.5);
    v *= smoothstep(21.0,43.0,z);
    return vec4(max(-0.19,v)*z,flute,crags,grit);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
