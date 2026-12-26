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
uniform float wind;
uniform float lamps;
uniform float wetness;
uniform float twilight;
uniform float focus;
uniform float motes;
uniform highp sampler2D sprigTex;
uniform highp sampler2D binsTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 cell = ivec2(floor(pixel));
    uint green = 0u;
    uint white = 0u;
    for (int j = 0; j < 16; j++) {
        vec4 leaves = texelFetch(sprigTex,cell+ivec2(80*j,0),0);
        if (dot(leaves,vec4(1.0)) > 0.5) { green = green | (1u << uint(j)); }
        if (j < 3) {
            vec4 cloth = texelFetch(binsTex,cell+ivec2(80*j,0),0);
            if (dot(cloth,vec4(1.0)) > 0.5) { white = white | (1u << uint(j)); }
        }
    }
    return vec4(float(green),float(white),0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
