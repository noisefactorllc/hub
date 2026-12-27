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
uniform float sunrise;
uniform float eruption;
uniform float wind;
uniform float steam;
uniform float frost;
uniform float clarity;
uniform float ripples;
uniform float flurries;
uniform float focus;
uniform sampler2D basinTex;
out vec4 fragColor;

vec4 draw(vec2 px) {
    ivec2 v = min(ivec2(px),ivec2(1278,1534));
    vec2 a = texelFetch(basinTex,v,0).xy;
    vec2 b = texelFetch(basinTex,v+ivec2(1,0),0).xy;
    vec2 c = texelFetch(basinTex,v+ivec2(0,1),0).xy;
    vec2 d = texelFetch(basinTex,v+ivec2(1,1),0).xy;
    return max(vec4(a.x,b.x,c.x,d.x),vec4(a.y,b.y,c.y,d.y));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
