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
uniform float sunbeams;
uniform float caustics;
uniform float coral;
uniform float clarity;
uniform float surface;
uniform sampler2D bedTex;
out vec4 fragColor;

// Coefficients of h(s,t) = x + y*s + z*t + w*s*t within a bed cell.
vec4 draw(vec2 pixel) {
    ivec2 i = ivec2(pixel);
    int l = max(i.x-1,0);
    int r = min(i.x,575);
    float a = texelFetch(bedTex,ivec2(l,i.y),0).x;
    float b = texelFetch(bedTex,ivec2(r,i.y),0).x;
    float c = texelFetch(bedTex,ivec2(l,i.y+1),0).x;
    float d = texelFetch(bedTex,ivec2(r,i.y+1),0).x;
    return vec4(a,b-a,c-a,a-b-c+d);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
