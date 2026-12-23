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
uniform sampler2D ridgeTex;
out vec4 fragColor;

vec4 draw(vec2 px) {
    vec4 top = vec4(-100.0);
    for (int i = -6; i <= 6; i++) {
        vec4 h = texelFetch(ridgeTex,ivec2(int(px.x),(int(px.y)+128+i)%128),0);
        if (i == 0) { top.x = h.x; }
        if (abs(i) <= 1) { top.y = max(top.y,h.y); }
        if (abs(i) <= 2) { top.z = max(top.z,h.z); }
        top.w = max(top.w,h.w);
    }
    return top;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
