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
uniform highp sampler2D lightTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 idx = ivec2(pixel);
    ivec2 hi = ivec2(textureSize(lightTex,0))-ivec2(1);
    float sum = 0.0;
    vec3 light = vec3(0.0);
    for (int k = -8; k<=8; k++) {
        float x = float(k);
        float fall = exp(-0.0481*x*x)+0.71*exp(-0.79*x*x);
        sum += fall;
        light += texelFetch(lightTex,clamp(idx+ivec2(0,k),ivec2(0),hi),0).rgb*fall;
    }
    return vec4(light/sum,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
