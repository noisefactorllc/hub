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
uniform sampler2D basinTex;
out vec4 fragColor;

ivec2 vertex(ivec2 q) { return ivec2(clamp(q.x,0,959),q.y%1024); }
vec4 draw(vec2 px) {
    ivec2 base = ivec2(px)*8;
    vec2 hi = vec2(-100.0);
    for (int i = 0; i <= 8; i++) {
        for (int j = 0; j <= 8; j++) {
            vec2 s = texelFetch(basinTex,vertex(base+ivec2(i,j)),0).xy;
            hi = max(hi,vec2(max(s.x,s.y),s.x));
        }
    }
    return vec4(hi,0.0,0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
