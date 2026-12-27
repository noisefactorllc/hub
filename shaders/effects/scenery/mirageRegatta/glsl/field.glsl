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
uniform float wind;
uniform float spray;
uniform float daylight;
uniform float caustics;
uniform float breakers;
uniform float cloudsHigh;
uniform float focus;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Match the corner hashes in both axes of the repeating reef bed.
float periodic(vec2 p, float n) {
    vec2 period = vec2(n,floor(0.66666667*n+0.5));
    vec2 q = p*period/vec2(12.0,8.0);
    vec2 cell = floor(q);
    vec2 lo = cell-period*floor(cell/period);
    vec2 hi = lo+vec2(1.0);
    hi -= period*floor(hi/period);
    vec2 f = fract(q);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(lo)),hashCell(ivec2(vec2(hi.x,lo.y))),f.x),
               mix(hashCell(ivec2(vec2(lo.x,hi.y))),hashCell(ivec2(hi)),f.x),f.y);
}

// Adjacent volume slices share one lookup. The other channels hold
// seamless low and high frequency erosion for the sunward rims.
vec4 draw(vec2 pixel) {
    vec2 i = floor(pixel);
    vec2 j = fract((i+vec2(37.0,131.0))/512.0)*512.0;
    vec2 p = i*vec2(12.0,8.0)/512.0;
    float low = 0.57*periodic(p,19.0)+0.277*periodic(p,41.0)+0.153*periodic(p,83.0);
    float high = 0.48*periodic(p,91.0)+0.31*periodic(p,157.0)+0.21*periodic(p,341.0);
    return vec4(hashCell(ivec2(i)),hashCell(ivec2(j)),low,high);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
