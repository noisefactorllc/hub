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
uniform float surf;
uniform float foam;
uniform float basalt;
uniform float horizonGlow;
uniform float mist;
uniform float exposure;
uniform sampler2D tideTex;
out vec4 fragColor;

vec2 depths(ivec2 p) {
    return texelFetch(tideTex,ivec2(p.x,p.y%576),0).xy;
}

// Store adjacent heights together for the intersection search.
vec4 draw(vec2 pixel) {
    ivec2 p = ivec2(pixel);
    int band = p.y/576;
    p = ivec2(p.x,p.y%576);
    vec2 a = depths(p);
    vec2 b = depths(p+ivec2(1,0));
    vec2 c = depths(p+ivec2(0,1));
    vec2 e = depths(p+ivec2(1,1));
    if (band==1) { return vec4(a.y,b.y,c.y,e.y); }
    return vec4(a.x,b.x,c.x,e.x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
