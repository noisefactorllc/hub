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
uniform float rift;
uniform float sunHeight;
uniform float dust;
uniform float wind;
uniform float ash;
uniform float unfold;
uniform float upheaval;
uniform float particles;
uniform float focus;
uniform float aperture;
uniform sampler2D fieldTex;
out vec4 fragColor;

vec4 draw(vec2 px) {
    ivec2 base = ivec2(px)*8;
    float hi = -100.0;
    for (int i = 0; i <= 8; i++) {
        for (int j = 0; j <= 8; j++) {
            hi = max(hi,texelFetch(fieldTex,min(base+ivec2(i,j),ivec2(767)),0).x);
        }
    }
    return vec4(hi);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
