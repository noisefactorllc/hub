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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float suspension;
uniform float striation;
uniform sampler2D wallsTex;
out vec4 fragColor;

// Bilinear cells never leave their corner bounds. Store the innermost
// reach of each wall so an open interval needs no detailed test.
vec4 draw(vec2 pixel) {
    ivec2 start = ivec2(pixel)*8;
    float a = -100.0;
    float b = 100.0;
    for (int j = 0; j<9; j++) {
        for (int i = 0; i<9; i++) {
            vec2 v = texelFetch(wallsTex,start+ivec2(i,j),0).xy;
            a = max(a,v.x);
            b = min(b,v.y);
        }
    }
    return vec4(a,b,0.0,0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
