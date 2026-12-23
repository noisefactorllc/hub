#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float steam;
uniform float minerals;
uniform float turquoise;
uniform float sunlight;
uniform float warmth;
uniform sampler2D blockTex;
out vec4 fragColor;

// Separable maxima bound nested squares around each block.
vec4 draw(vec2 px) {
    vec4 top = vec4(-100.0);
    for (int i = -6; i <= 6; i++) {
        float h = texelFetch(blockTex,ivec2(clamp(int(px.x)+i,0,119),int(px.y)),0).x;
        if (i == 0) { top.x = h; }
        if (abs(i) <= 1) { top.y = max(top.y,h); }
        if (abs(i) <= 2) { top.z = max(top.z,h); }
        top.w = max(top.w,h);
    }
    return top;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
