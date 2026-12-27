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
uniform float ochre;
uniform float torch;
uniform float karst;
uniform float skylight;
uniform float embers;
uniform float pools;
uniform sampler2D ridgeTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 base = ivec2(floor(pixel)*4.0);
    vec4 peak = vec4(-9.0);
    for (int j = 0; j<4; j++) {
        for (int i = 0; i<4; i++) {
            peak = max(peak,texelFetch(ridgeTex,base+ivec2(i,j),0));
        }
    }
    return peak;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
