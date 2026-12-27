#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float revolve;
uniform float tide;
uniform float basalt;
uniform float rain;
uniform float patina;
uniform float ember;
uniform float storm;
uniform sampler2D bedTex;
out vec4 fragColor;

// Include the shared border so the bound encloses every bilinear cell.
vec4 draw(vec2 pixel) {
    ivec2 base = ivec2(pixel)*8;
    float peak = -7.0;
    for (int i = 0; i<9; i++) {
        for (int j = 0; j<9; j++) {
            ivec2 cell = min(base+ivec2(i,j),ivec2(1023,1407));
            peak = max(peak,texelFetch(bedTex,cell,0).x);
        }
    }
    return vec4(peak,0.0,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
