#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float tide;
uniform float dusk;
uniform float lanterns;
uniform float mist;
uniform float ripple;
uniform float weathering;
uniform float drift;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Each row holds two staggered banks of stones and tide-washed rubble.
// Periodic integer keys keep every boulder in place across the loop.
vec4 draw(vec2 pixel) {
    vec2 cell = floor(pixel);
    int layer = int(pixel.y)%3;
    float j = cell.x;
    float r = hashCell(ivec2(cell));
    float v = hashCell(ivec2(cell+vec2(71.0,37.0)));
    float w = hashCell(ivec2(cell+vec2(117.0,139.0)));
    float x = 4.291+0.271*(r-0.5);
    float z = (v-0.5)*0.173;
    float size = 0.531+0.193*w;
    float flatten = 0.47+0.231*v;
    if (int(j)%3==0) { flatten = 0.607+0.091*v; }
    if (layer==1) {
        x = 3.549+0.271*(r-0.5);
        z = 0.371+0.193*(v-0.5);
        size = 0.391+0.247*w;
        if (r<0.159) { size *= 0.39; }
        flatten = 0.391+0.231*r;
    }
    if (layer==2) {
        x = 3.171+0.517*(r-0.5);
        z = (v-0.5)*0.553;
        size = 0.107+0.281*w;
        if (r>0.871) { size *= 0.17; }
        flatten = 0.351+0.239*v;
    }
    if (int(j+cell.y)%4==1) { flatten += 0.179; }
    return vec4(x,z,size,flatten);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
