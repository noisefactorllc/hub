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
uniform float sag;
uniform float sunrise;
uniform float overgrowth;
uniform float haze;
uniform float enamel;
uniform float swing;
uniform sampler2D capTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 base = ivec2(pixel)*4;
    vec2 extent = vec2(-91.0);
    for (int j = 0; j<4; j++) {
        for (int i = 0; i<4; i++) {
            extent = max(extent,texelFetch(capTex,base+ivec2(i,j),0).xy);
        }
    }
    return vec4(extent,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
