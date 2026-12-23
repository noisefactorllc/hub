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
uniform sampler2D fountainTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    vec2 center = (pixel-vec2(32.0,28.0))/54.0;
    vec4 mask = vec4(0.0);
    for (int j = 0; j<3; j++) {
        uint bits = 0u;
        for (int k = 0; k<24; k++) {
            vec2 pos = texelFetch(fountainTex,ivec2(j*24+k,0),0).xy;
            vec2 v = pos-center;
            if (dot(v,v)<0.00692) { bits = bits | (1u << uint(k)); }
        }
        mask[j] = float(bits);
    }
    return mask;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
