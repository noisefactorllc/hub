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
uniform float altitude;
uniform float icebergs;
uniform float glacierBlue;
uniform float ripples;
uniform float twilight;
uniform float warmth;
uniform sampler2D stonesTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 cell = ivec2(pixel);
    int x = (cell.x+1)%1536;
    int y = min(cell.y+1,319);
    return vec4(texelFetch(stonesTex,cell,0).x,texelFetch(stonesTex,ivec2(x,cell.y),0).x,
                texelFetch(stonesTex,ivec2(cell.x,y),0).x,texelFetch(stonesTex,ivec2(x,y),0).x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
