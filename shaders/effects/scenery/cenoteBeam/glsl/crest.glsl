#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float drift;
uniform float altitude;
uniform float sunbeam;
uniform float clarity;
uniform float caustics;
uniform float ripples;
uniform float foliage;
uniform float mist;
uniform sampler2D waveTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 p = ivec2(pixel);
    return vec4(texelFetch(waveTex,p,0).x,texelFetch(waveTex,p+ivec2(1,0),0).x,
                texelFetch(waveTex,p+ivec2(0,1),0).x,texelFetch(waveTex,p+ivec2(1),0).x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
