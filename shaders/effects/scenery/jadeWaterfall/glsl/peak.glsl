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
uniform float cascades;
uniform float emerald;
uniform float sunbeams;
uniform float moss;
uniform float mist;
uniform float warmth;
uniform sampler2D quadTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 start = ivec2(pixel)*8;
    vec4 hi = vec4(-100.0);
    for (int j = 0; j < 8; j++) {
        for (int i = 0; i < 8; i++) {
            hi = max(hi,texelFetch(quadTex,start+ivec2(i,j),0));
        }
    }
    return vec4(max(max(hi.x,hi.y),max(hi.z,hi.w)));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
