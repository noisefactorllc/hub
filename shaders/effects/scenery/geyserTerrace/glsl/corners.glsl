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
uniform float steam;
uniform float minerals;
uniform float turquoise;
uniform float sunlight;
uniform float warmth;
uniform sampler2D basinTex;
out vec4 fragColor;

ivec2 vertex(ivec2 q) { return ivec2(clamp(q.x,0,959),q.y%1024); }
vec4 draw(vec2 px) {
    ivec2 v = min(ivec2(px),ivec2(958,1023));
    vec2 a = texelFetch(basinTex,v,0).xy;
    vec2 b = texelFetch(basinTex,v+ivec2(1,0),0).xy;
    vec2 c = texelFetch(basinTex,vertex(v+ivec2(0,1)),0).xy;
    vec2 d = texelFetch(basinTex,vertex(v+ivec2(1,1)),0).xy;
    return max(vec4(a.x,b.x,c.x,d.x),vec4(a.y,b.y,c.y,d.y));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
