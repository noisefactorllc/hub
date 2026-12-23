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
uniform float sunlight;
uniform float ripples;
uniform float wind;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }

// A continuous periodic patch of sandstone, with pores, fractures and beds.
vec4 strata(vec2 p) {
    float grit = noise2(389.0*p);
    float broad = fbm(15.0*p);
    float pits = fbm(69.0*p+vec2(2.7*broad));
    float joint = noise2(36.0*p+vec2(0.95*pits));
    float rift = 1.0-smoothstep(0.0,0.026,abs(joint-0.5));
    return vec4(broad,pits,grit,rift*sq(sat((pits-0.22)*2.6)));
}

vec4 draw(vec2 pixel) {
    vec2 uv = pixel/512.0;
    vec2 p = abs(2.0*uv-vec2(1.0));
    return strata(p);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
