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
uniform float fill;
uniform float pressure;
uniform float lamps;
uniform float weather;
uniform float focus;
uniform float motes;
uniform sampler2D basinTex;
out vec4 fragColor;

vec4 draw(vec2 px) {
    ivec2 v = min(ivec2(px),ivec2(382,1534));
    return vec4(texelFetch(basinTex,v,0).x,texelFetch(basinTex,v+ivec2(1,0),0).x,
                texelFetch(basinTex,v+ivec2(0,1),0).x,texelFetch(basinTex,v+ivec2(1,1),0).x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
