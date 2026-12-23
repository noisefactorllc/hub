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
uniform float inclination;
uniform float bank;
uniform float eclipse;
uniform float shear;
uniform float ice;
uniform float debris;
uniform float focus;
uniform float corona;
uniform float halo;
uniform sampler2D flowTex;
out vec4 fragColor;

vec4 cell(ivec2 pos) {
    return texelFetch(flowTex,pos & ivec2(511,127),0);
}

vec4 draw(vec2 pixel) {
    ivec2 q = ivec2(pixel);
    vec4 c = cell(q);
    vec2 grad = vec2(cell(q+ivec2(1,0)).w,cell(q+ivec2(0,1)).w)-vec2(c.w);
    return vec4(c.xy-grad,0.0,c.w);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
