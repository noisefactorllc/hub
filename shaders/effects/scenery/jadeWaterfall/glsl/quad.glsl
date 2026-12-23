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
uniform float cascades;
uniform float emerald;
uniform float sunbeams;
uniform float moss;
uniform float mist;
uniform float warmth;
uniform sampler2D landTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 p = ivec2(pixel);
    int high = min(1183,p.x+1);
    int top = (p.y+1)%576;
    return vec4(texelFetch(landTex,p,0).x,
                texelFetch(landTex,ivec2(high,p.y),0).x,
                texelFetch(landTex,ivec2(p.x,top),0).x,
                texelFetch(landTex,ivec2(high,top),0).x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
