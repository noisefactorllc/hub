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
uniform float shutter;
uniform float lamps;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Accumulate periodic grains and exact slopes for the trowelled adobe.
vec3 mineral(vec2 p, float rate) {
    vec2 g = fract(p)*rate;
    vec2 i = floor(g);
    vec2 j = i+vec2(1.0);
    j -= rate*floor(j/rate);
    vec2 f = fract(g);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    vec2 slope = 6.0*f*(vec2(1.0)-f)*rate;
    float a = hashCell(ivec2(i));
    float b = hashCell(ivec2(vec2(j.x,i.y)));
    float c = hashCell(ivec2(vec2(i.x,j.y)));
    float d = hashCell(ivec2(j));
    float x = mix(a,b,u.x);
    float y = mix(c,d,u.x);
    return vec3(mix(x,y,u.y),slope.x*mix(b-a,d-c,u.y),slope.y*(y-x));
}
vec4 draw(vec2 pixel) {
    vec2 uv = floor(pixel)/512.0;
    vec3 f = 0.499*mineral(uv,23.0)+0.263*mineral(uv+vec2(0.37),47.0);
    f += 0.137*mineral(uv+vec2(0.51),97.0)+0.071*mineral(uv+vec2(0.73),197.0);
    f += 0.03*mineral(uv+vec2(0.62),389.0);
    return vec4(f.x,f.yz*0.0169,hashCell(ivec2(pixel)));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
