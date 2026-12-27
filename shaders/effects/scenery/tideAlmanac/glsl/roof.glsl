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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float heave;
uniform float wash;
uniform sampler2D landTex;
out vec4 fragColor;

// Include the shared border so the bound encloses every bilinear cell.
vec4 draw(vec2 pixel) {
    ivec2 base = ivec2(pixel)*8;
    float peak = -7.0;
    float inner = -7.0;
    for (int i = 0; i<9; i++) {
        for (int j = 0; j<9; j++) {
            ivec2 cell = min(base+ivec2(i,j),ivec2(1023));
            float h = texelFetch(landTex,cell,0).x;
            peak = max(peak,h);
            // The original easternmost tile ended one column early.
            if (cell.x<960) { inner = max(inner,h); }
        }
    }
    return vec4(peak,inner,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
