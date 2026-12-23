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
uniform float aurora;
uniform float lichen;
uniform float foliage;
uniform float ripples;
uniform float stars;
uniform sampler2D landTex;
out vec4 fragColor;

// Keep the bilinear patch together for a single fetch per ray cell.
vec4 draw(vec2 pixel) {
    ivec2 a = ivec2(pixel);
    ivec2 b = ivec2(min(a.x+1,1151),(a.y+1)%768);
    return vec4(texelFetch(landTex,a,0).x,texelFetch(landTex,ivec2(b.x,a.y),0).x,
                texelFetch(landTex,ivec2(a.x,b.y),0).x,texelFetch(landTex,b,0).x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
