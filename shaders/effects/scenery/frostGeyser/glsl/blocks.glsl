#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float sunrise;
uniform float eruption;
uniform float wind;
uniform float steam;
uniform float frost;
uniform float clarity;
uniform float ripples;
uniform float flurries;
uniform float focus;
uniform sampler2D basinTex;
out vec4 fragColor;

vec4 draw(vec2 px) {
    ivec2 base = ivec2(px)*8;
    vec2 hi = vec2(-100.0);
    for (int i = 0; i <= 8; i++) {
        for (int j = 0; j <= 8; j++) {
            vec2 s = texelFetch(basinTex,min(base+ivec2(i,j),ivec2(1279,1535)),0).xy;
            hi = max(hi,vec2(max(s.x,s.y),s.x));
        }
    }
    return vec4(hi,0.0,0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
