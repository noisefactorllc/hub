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
uniform float canopy;
uniform float sunbeams;
uniform float leaves;
uniform float mist;
uniform float warmth;
uniform sampler2D listTex;
out vec4 fragColor;

// Only visit groups which contribute to the current tile. The lanes
// are ordered by distance so the nearest solid trunk ends traversal.
vec4 draw(vec2 pixel) {
    ivec2 p = ivec2(pixel);
    vec4 lanes = vec4(0.0);
    for (int j = 0; j<4; j++) {
        float bits = 0.0;
        for (int i = 23; i>=0; i--) {
            vec4 m = texelFetch(listTex,p+ivec2(64*i,44*j),0);
            bits = bits*2.0+step(1.0,dot(m,vec4(1.0)));
        }
        lanes[j] = bits;
    }
    return lanes;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
