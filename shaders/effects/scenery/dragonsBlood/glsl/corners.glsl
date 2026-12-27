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
uniform float spread;
uniform float wind;
uniform float veil;
uniform float resin;
uniform float sunset;
uniform float focus;
uniform float motes;
uniform highp sampler2D fieldTex;
out vec4 fragColor;

vec4 draw(vec2 px) {
    ivec2 v = min(ivec2(px),ivec2(1278,1342));
    return vec4(texelFetch(fieldTex,v,0).x,texelFetch(fieldTex,v+ivec2(1,0),0).x,
                texelFetch(fieldTex,v+ivec2(0,1),0).x,texelFetch(fieldTex,v+ivec2(1,1),0).x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
