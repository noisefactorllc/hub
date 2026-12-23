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
uniform float altitude;
uniform float lavender;
uniform float sunlight;
uniform float breeze;
uniform float haze;
uniform float warmth;
uniform sampler2D landTex;
out vec4 fragColor;

// Keep the bilinear patch together for a single fetch per ray cell.
vec4 draw(vec2 pixel) {
    ivec2 a = ivec2(pixel);
    ivec2 b = min(a+ivec2(1),ivec2(1151,767));
    return vec4(texelFetch(landTex,a,0).x,texelFetch(landTex,ivec2(b.x,a.y),0).x,
                texelFetch(landTex,ivec2(a.x,b.y),0).x,texelFetch(landTex,b,0).x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
