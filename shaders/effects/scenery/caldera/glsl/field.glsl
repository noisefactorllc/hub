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
uniform float eruption;
uniform float wind;
uniform float charge;
uniform float river;
uniform float shimmer;
uniform float embers;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// A continuous row of ascending smoke wraps the turbulent vertical
// coordinate. Store neighboring slices side by side in the channels.
vec4 draw(vec2 pixel) {
    vec2 p = floor(pixel);
    vec4 value = vec4(0.0);
    for (int i = 0; i<4; i++) {
        vec2 q = p+vec2(17.0,7.0)*float(i);
        q -= floor(q/vec2(128.0,16.0))*vec2(128.0,16.0);
        value[i] = hashCell(ivec2(q));
    }
    return value;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
