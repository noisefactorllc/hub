#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float fan;
uniform float sunrise;
uniform float luster;
uniform float chop;
uniform float salinity;
uniform float motes;
uniform float focus;
uniform sampler2D soilTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 start = ivec2(pixel)*8;
    float h = -1.0;
    for (int y = 0; y<9; y++) {
        for (int x = 0; x<9; x++) {
            ivec2 i = min(start+ivec2(x,y),ivec2(639,703));
            h = max(h,texelFetch(soilTex,i,0).x);
        }
    }
    return vec4(h+0.00001,0.0,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
