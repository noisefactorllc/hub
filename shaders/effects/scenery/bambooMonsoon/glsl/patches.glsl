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
uniform float rain;
uniform float lanterns;
uniform float mist;
uniform float wind;
uniform float focus;
uniform sampler2D bedTex;
out vec4 fragColor;

// Four heights of each bilinear patch in the winding stone path.
vec4 draw(vec2 pixel) {
    ivec2 a = ivec2(pixel);
    ivec2 b = ivec2(min(639,a.x+1),(a.y+1)%960);
    return vec4(texelFetch(bedTex,a,0).x,texelFetch(bedTex,ivec2(b.x,a.y),0).x,
                texelFetch(bedTex,ivec2(a.x,b.y),0).x,texelFetch(bedTex,b,0).x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
