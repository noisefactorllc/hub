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
uniform sampler2D bankTex;
out vec4 fragColor;

// Each texel covers a patch of bilinear cells, including the outer
// sample on both axes. Use the same bounds above and below water.
vec4 draw(vec2 pixel) {
    ivec2 origin = ivec2(floor(pixel))*4;
    float top = -100.0;
    for (int y = 0; y<5; y++) {
        for (int x = 0; x<5; x++) {
            ivec2 i = min(origin+ivec2(x,y),ivec2(639,575));
            top = max(top,texelFetch(bankTex,i,0).x);
        }
    }
    return vec4(top,0.0,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
