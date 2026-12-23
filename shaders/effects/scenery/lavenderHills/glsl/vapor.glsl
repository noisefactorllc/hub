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
uniform float lavender;
uniform float sunlight;
uniform float breeze;
uniform float haze;
uniform float warmth;
uniform sampler2D curlsTex;
out vec4 fragColor;

// Pack adjacent slices together, with a periodic one-texel apron
// so interpolation across a tile edge never reads a different slice.
vec4 draw(vec2 pixel) {
    vec2 tile = floor(pixel/65.0);
    vec2 off = fract((floor(pixel)-tile*65.0)/64.0)*64.0;
    float z = fract((tile.x+8.0*tile.y+1.0)/64.0)*64.0;
    vec2 nextTile = vec2(fract(z/8.0)*8.0,floor(z/8.0));
    vec4 a = texelFetch(curlsTex,ivec2(tile*64.0+off),0);
    vec4 b = texelFetch(curlsTex,ivec2(nextTile*64.0+off),0);
    return vec4(a.x,b.x,a.y,b.y);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
