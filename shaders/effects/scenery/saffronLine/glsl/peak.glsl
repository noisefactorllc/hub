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
uniform float curve;
uniform float snowline;
uniform float sunburst;
uniform float gold;
uniform float windage;
uniform float needles;
uniform float focus;
uniform sampler2D ledgeTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 base = ivec2(pixel)*4;
    float highest = -100.0;
    for (int k = 0; k < 16; k++) {
        highest = max(highest,texelFetch(ledgeTex,base+ivec2(k%4,k/4),0).x);
    }
    return vec4(highest);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
