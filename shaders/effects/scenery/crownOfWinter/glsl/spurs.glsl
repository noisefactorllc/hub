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
uniform float curtain;
uniform float braid;
uniform float power;
uniform float beacon;
uniform float ripples;
uniform float wind;
uniform float snow;
uniform float focus;
uniform highp sampler2D landTex;
out vec4 fragColor;

// Bounds enclose the endpoints of every linear segment in the column.
float crest(int x, int z) {
    vec2 lo = vec2(texelFetch(landTex,ivec2(x,z),0).x,texelFetch(landTex,ivec2(x,z+1),0).x);
    vec2 hi = vec2(texelFetch(landTex,ivec2(x,z+2),0).x,texelFetch(landTex,ivec2(x,z+3),0).x);
    vec2 peak = max(lo,hi);
    return max(peak.x,peak.y);
}

vec4 draw(vec2 pixel) {
    int x = int(pixel.x);
    int row = int(pixel.y)*16;
    return vec4(crest(x,row),crest(x,row+4),crest(x,row+8),crest(x,row+12));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
