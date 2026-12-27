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
uniform float foliage;
uniform float daylight;
uniform float steam;
uniform float ripple;
uniform float focus;
uniform float motes;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float tile(vec2 p, vec2 count) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    vec2 a = l-count*floor(l/count);
    vec2 b = a+vec2(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}

// All periods close in both axes. Use a finer, stationary field for
// metal pitting than for the moving clumps of leaves behind the glass.
float grain(vec2 p,float rate) {
    vec2 k = vec2(rate);
    return 0.531*tile(p*k,k)+0.277*tile(p*(2.0*k),2.0*k)+0.133*tile(p*(4.0*k),4.0*k)+0.059*tile(p*(8.0*k),8.0*k);
}
vec4 draw(vec2 pixel) {
    float t = 6.28318530718*fract(time);
    vec2 st = pixel/512.0;
    float a = grain(st,9.0);
    float b = grain(st+vec2(0.036*a),31.0);
    float c = grain(st+0.0061*vec2(cos(t),sin(t)),14.0);
    float leaf = tile(st*174.0,vec2(174.0));
    return vec4(a,b,c-0.5+(a-0.5)*0.481+(b-0.5)*0.191+0.211*(leaf-0.5),hashCell(ivec2(floor(pixel))));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
