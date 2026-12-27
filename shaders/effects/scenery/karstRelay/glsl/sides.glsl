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
uniform float sag;
uniform float sunrise;
uniform float overgrowth;
uniform float haze;
uniform float enamel;
uniform float swing;
uniform sampler2D karstTex;
out vec4 fragColor;

// Horizontal pairs at consecutive rows provide both bilinear patches.
vec4 draw(vec2 pixel) {
    ivec2 p = ivec2(pixel);
    ivec2 b = ivec2(min(1023,p.x+1),p.y);
    return vec4(texelFetch(karstTex,p,0).xy,texelFetch(karstTex,b,0).xy);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
