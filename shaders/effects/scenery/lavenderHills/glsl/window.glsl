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
uniform sampler2D stemsTex;
out vec4 fragColor;

// Pack adjacent stalk heights for a sliding window test. Read contiguous
// groups before gathering the visible roots in depth order.
vec4 draw(vec2 pixel) {
    ivec2 p = ivec2(pixel);
    return vec4(texelFetch(stemsTex,p,0).x,
                texelFetch(stemsTex,ivec2(min(767,p.x+1),p.y),0).x,
                texelFetch(stemsTex,ivec2(min(767,p.x+2),p.y),0).x,
                texelFetch(stemsTex,ivec2(min(767,p.x+3),p.y),0).x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
