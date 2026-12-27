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
uniform float flight;
uniform float wingbeat;
uniform float silkTint;
uniform float lanterns;
uniform float mist;
uniform float ripples;
uniform float motes;
uniform float focus;
uniform sampler2D soilTex;
out vec4 fragColor;

// Include the shared corner samples on the far edges of each tile.
vec4 draw(vec2 pixel) {
    ivec2 base = ivec2(floor(pixel)*8.0);
    float top = 0.0;
    for (int y = 0; y<=8; y++) {
        for (int x = 0; x<=8; x++) {
            ivec2 cell = min(base+ivec2(x,y),ivec2(767,767));
            top = max(top,texelFetch(soilTex,cell,0).x);
        }
    }
    return vec4(top+0.00001,0.0,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
