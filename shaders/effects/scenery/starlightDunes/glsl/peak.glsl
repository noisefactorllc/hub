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
uniform float milkyway;
uniform float stars;
uniform float airglow;
uniform float ripples;
uniform float moonlight;
uniform sampler2D landTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 base = ivec2(pixel)*8;
    vec2 high = vec2(-4.0);
    for (int y = 0; y<=8; y++) {
        for (int x = 0; x<=8; x++) {
            ivec2 j = ivec2(min(base.x+x,511),(base.y+y)%384);
            vec2 h = texelFetch(landTex,j,0).xy;
            high = max(high,h);
        }
    }
    return vec4(high,0.0,0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
