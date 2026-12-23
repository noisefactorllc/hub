#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float glide;
uniform float altitude;
uniform float sunrise;
uniform float mist;
uniform float ripples;
uniform float foliage;
uniform float clouds;
uniform float shimmer;
uniform sampler2D ridgeTex;
out vec4 fragColor;

float rowZ(float i) {
    if (i<1.0) { return 0.00001; }
    if (i<192.0) { return 2.93*exp((i-192.0)*0.014440566262); }
    return 2.93*exp((i-192.0)*0.007220283131);
}

// Bound the unstepped profile on a complete row interval.
vec4 draw(vec2 pixel) {
    ivec2 index = ivec2(pixel);
    int j = 8*index.y;
    float top = -100000.0;
    float adjacent = -100000.0;
    float nearZ = rowZ(float(j)*8.0);
    float farZ = rowZ(float(j+8)*8.0);
    for (int i = 0; i<8; i++) {
        vec4 h = texelFetch(ridgeTex,ivec2(index.x,j+i),0);
        top = max(top,h.x);
        float other = h.y;
        adjacent = max(adjacent,other);
    }
    // Conservative ceiling of the angular height in this block and
    // every block behind it, seen from a zero-height origin.
    float ceiling = 0.0;
    for (int k = j; k<120; k++) {
        vec4 q = texelFetch(ridgeTex,ivec2(index.x,k),0);
        ceiling = max(ceiling,(max(q.x,q.y)+0.251)/q.z);
    }
    farZ = ceiling;
    return vec4(top,adjacent,nearZ,farZ);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
