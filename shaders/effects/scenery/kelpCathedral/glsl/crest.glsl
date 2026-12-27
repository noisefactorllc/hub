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
uniform sampler2D waveTex;
out vec4 fragColor;

// Save the height corners of each interpolation cell together.
vec4 draw(vec2 pixel) {
    ivec2 a = ivec2(pixel);
    ivec2 b = min(a+ivec2(1),ivec2(385,577));
    return vec4(texelFetch(waveTex,a,0).x,texelFetch(waveTex,ivec2(b.x,a.y),0).x,texelFetch(waveTex,ivec2(a.x,b.y),0).x,texelFetch(waveTex,b,0).x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
