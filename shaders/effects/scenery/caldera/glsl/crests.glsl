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
uniform float eruption;
uniform float wind;
uniform float charge;
uniform float river;
uniform float shimmer;
uniform float embers;
uniform sampler2D basinTex;
out vec4 fragColor;

// Maximum projected elevation over each depth interval, including
// the interpolation margin across adjacent azimuth columns.
vec4 draw(vec2 pixel) {
    int x = int(pixel.x);
    int row = int(pixel.y)*16;
    vec4 crest = vec4(-100.0);
    for (int j = 0; j<4; j++) {
        for (int i = 0; i<4; i++) {
            float y = texelFetch(basinTex,ivec2(x,row+4*j+i),0).x;
            crest[j] = max(crest[j],y);
        }
    }
    return crest;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
