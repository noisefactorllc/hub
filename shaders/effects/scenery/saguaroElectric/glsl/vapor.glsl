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
uniform float sunset;
uniform float lightning;
uniform float rain;
uniform float spines;
uniform float wind;
uniform float blossoms;
uniform float petals;
uniform float focus;
uniform sampler2D densityTex;
out vec4 fragColor;

// Duplicate the first row and column at the tile seams. The next
// slice is the upper endpoint of the trilinear interpolation.
vec4 draw(vec2 pixel) {
    ivec2 px = ivec2(pixel);
    ivec2 tile = px/65;
    int k = (tile.x+8*tile.y+1)%64;
    ivec2 next = px-65*tile+65*ivec2(k%8,k/8);
    vec2 a = texelFetch(densityTex,px,0).xy;
    vec2 b = texelFetch(densityTex,next,0).xy;
    return vec4(a.x,b.x,a.y,b.y);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
