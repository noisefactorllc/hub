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
uniform float umbra;
uniform float storm;
uniform float corona;
uniform float current;
uniform float flux;
uniform float lift;
uniform float mercury;
uniform float roughness;
uniform float dustfall;
uniform float focus;
uniform sampler2D rangeTex;
out vec4 fragColor;

// Front-to-back skyline bounds for fast interval rejection.
vec4 draw(vec2 pixel) {
    ivec2 cell = ivec2(pixel);
    float high = -9.0;
    vec4 envelope = vec4(0.0);
    for (int j = 0; j<4; j++) {
        for (int i = 0; i<4; i++) {
            high = max(high,texelFetch(rangeTex,ivec2(cell.x,cell.y*16+4*j+i),0).x);
        }
        envelope[j] = high;
    }
    return envelope;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
