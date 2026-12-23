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
uniform float surf;
uniform float sheen;
uniform float twilight;
uniform float incandescence;
uniform float steam;
uniform float ejecta;
uniform sampler2D surroundTex;
out vec4 fragColor;

// Overlapping bounds keep every sample along the segment inside
// a known window, including intervals that straddle the repeat.
vec4 draw(vec2 pixel) {
    ivec2 cell = ivec2(pixel);
    vec2 high = vec2(-2.0);
    vec4 center = texelFetch(surroundTex,cell,0);
    for (int j = -1; j<=1; j++) {
        int z = (cell.y+160+3*j)%160;
        for (int i = -1; i<=1; i++) {
            ivec2 index = ivec2(clamp(cell.x+3*i,0,531),z);
            high = max(high,texelFetch(surroundTex,index,0).xy);
        }
    }
    return vec4(high,center.xy);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
