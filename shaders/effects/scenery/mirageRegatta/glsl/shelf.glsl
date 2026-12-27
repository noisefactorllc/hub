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
uniform float spray;
uniform float daylight;
uniform float caustics;
uniform float breakers;
uniform float cloudsHigh;
uniform float focus;
uniform sampler2D coralTex;
out vec4 fragColor;

// Pack the four height samples for each bilinear reef patch together.
// Refraction can then advance with one dependent read per step.
vec4 draw(vec2 pixel) {
    ivec2 a = ivec2(pixel);
    ivec2 b = (a+ivec2(1))%ivec2(864,576);
    return vec4(texelFetch(coralTex,a,0).x,texelFetch(coralTex,ivec2(b.x,a.y),0).x,
                texelFetch(coralTex,ivec2(a.x,b.y),0).x,texelFetch(coralTex,b,0).x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
