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
uniform sampler2D landTex;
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
    float nearZ = rowZ(float(j)*1.0);
    float farZ = rowZ(float(j+8)*1.0);
    for (int i = 0; i<9; i++) {
        vec4 h = texelFetch(landTex,ivec2(index.x,j+i),0);
        top = max(top,h.x);
        float other = texelFetch(landTex,ivec2(min(index.x+1,1279),j+i),0).x;
        adjacent = max(adjacent,other);
    }
    return vec4(top,adjacent,nearZ,farZ);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
