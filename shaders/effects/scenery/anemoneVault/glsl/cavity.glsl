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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float curl;
uniform float pulse;
uniform sampler2D landTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 a = ivec2(pixel);
    ivec2 b = min(a+ivec2(1),ivec2(textureSize(landTex,0))-ivec2(1));
    return vec4(texelFetch(landTex,a,0).x,texelFetch(landTex,ivec2(b.x,a.y),0).x,texelFetch(landTex,ivec2(a.x,b.y),0).x,texelFetch(landTex,b,0).x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
