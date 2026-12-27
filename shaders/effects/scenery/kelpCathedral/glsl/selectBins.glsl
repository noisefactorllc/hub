#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float surge;
uniform float altitude;
uniform float sunrays;
uniform float kelpGlow;
uniform float clarity;
uniform float school;
uniform float plankton;
uniform sampler2D maskTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    vec4 groups = vec4(0.0);
    for (int i = 0; i<24; i++) {
        vec4 b = texelFetch(maskTex,ivec2(pixel)+ivec2(96*i,0),0);
        groups += float(1u<<uint(i))*step(vec4(0.5),b);
    }
    return groups;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
