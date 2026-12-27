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
uniform float fill;
uniform float pressure;
uniform float lamps;
uniform float weather;
uniform float focus;
uniform float motes;
uniform sampler2D skyTex;
out vec4 fragColor;

// Consecutive blocks overlap at their common vertex. Linear
// interpolation of adjacent maxima bounds every interpolated height.
vec4 draw(vec2 pixel) {
    int i = int(pixel.x);
    int j = int(pixel.y)*32;
    vec4 tops = vec4(-100.0);
    float h = texelFetch(skyTex,ivec2(i,j),0).x;
    for (int k = 0; k < 4; k++) {
        float peak = h;
        for (int m = 1; m <= 8; m++) {
            h = texelFetch(skyTex,ivec2(i,j+8*k+m),0).x;
            peak = max(peak,h);
        }
        tops[k] = peak;
    }
    return tops;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
