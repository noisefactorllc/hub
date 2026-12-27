#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float blossom;
uniform float sunbeams;
uniform float breeze;
uniform float moss;
uniform float petals;
uniform float drift;
uniform float warmth;
uniform sampler2D gardenTex;
out vec4 fragColor;

// Box-filter premultiplied petals and leaves once. Blend by projected
// leaf size so close blades keep their full edge and distant ones settle.
vec4 draw(vec2 pixel) {
    ivec2 i = ivec2(floor(pixel))*2;
    return 0.25*(texelFetch(gardenTex,i,0)+texelFetch(gardenTex,i+ivec2(1,0),0)
              +texelFetch(gardenTex,i+ivec2(0,1),0)+texelFetch(gardenTex,i+ivec2(1),0));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
