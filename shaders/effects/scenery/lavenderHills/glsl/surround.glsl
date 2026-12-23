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
uniform sampler2D boundsTex;
out vec4 fragColor;

// Overlapping bounds keep every sample along the segment inside
// a known window, including intervals that straddle the repeat.
vec4 draw(vec2 pixel) {
    ivec2 cell = ivec2(pixel);
    vec2 high = vec2(-2.0);
    vec4 center = texelFetch(boundsTex,cell,0);
    for (int j = -1; j<=1; j++) {
        int z = clamp(cell.y+1*j,0,127);
        for (int i = -1; i<=1; i++) {
            ivec2 index = ivec2(clamp(cell.x+1*i,0,191),z);
            high = max(high,texelFetch(boundsTex,index,0).xy);
        }
    }
    return vec4(high,center.xy);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
