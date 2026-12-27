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
uniform sampler2D reefTex;
out vec4 fragColor;

// Save the height corners of each interpolation cell together.
vec4 draw(vec2 pixel) {
    ivec2 a = ivec2(pixel);
    ivec2 b = ivec2((a.x+1)%336,min(505,a.y+1));
    return vec4(texelFetch(reefTex,a,0).x,texelFetch(reefTex,ivec2(b.x,a.y),0).x,texelFetch(reefTex,ivec2(a.x,b.y),0).x,texelFetch(reefTex,b,0).x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
