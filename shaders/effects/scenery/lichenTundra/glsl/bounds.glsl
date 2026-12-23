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
uniform float aurora;
uniform float lichen;
uniform float foliage;
uniform float ripples;
uniform float stars;
uniform sampler2D landTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 start = ivec2(pixel)*6-ivec2(1);
    float high = -9.0;
    for (int j = 0; j<8; j++) {
        for (int i = 0; i<8; i++) {
            ivec2 p = ivec2(clamp(start.x+i,0,1151),(start.y+j+768)%768);
            high = max(high,texelFetch(landTex,p,0).x);
        }
    }
    return vec4(high,0.0,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
