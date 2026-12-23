#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float drift;
uniform float altitude;
uniform float sunbeam;
uniform float clarity;
uniform float caustics;
uniform float ripples;
uniform float foliage;
uniform float mist;
uniform sampler2D summitTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 origin = ivec2(floor(pixel))*4;
    float top = -100.0;
    for (int y = 0; y<4; y++) {
        for (int x = 0; x<4; x++) {
            top = max(top,texelFetch(summitTex,origin+ivec2(x,y),0).x);
        }
    }
    return vec4(top,0.0,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
