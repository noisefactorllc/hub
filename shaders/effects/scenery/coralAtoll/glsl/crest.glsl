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
uniform float sunbeams;
uniform float caustics;
uniform float coral;
uniform float clarity;
uniform float surface;
uniform sampler2D bedTex;
out vec4 fragColor;

// The extra border contains the full support of the bilinear bed.
vec4 draw(vec2 pixel) {
    ivec2 start = ivec2(pixel)*12;
    float peak = -1.0;
    for (int y = 0; y<14; y++) {
        for (int x = 0; x<14; x++) {
            ivec2 index = ivec2(clamp(start.x+x-1,0,575),start.y+y);
            peak = max(peak,texelFetch(bedTex,index,0).x);
        }
    }
    return vec4(peak,0.0,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
