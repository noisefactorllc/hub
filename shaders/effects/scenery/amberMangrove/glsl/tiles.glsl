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
uniform float canopy;
uniform float ripples;
uniform float mist;
uniform float tannin;
uniform sampler2D spanTex;
out vec4 fragColor;

// Match the group ordering in the ray walk. Each lane stores a
// lossless set of candidate branches in the shared tile surface.
vec4 draw(vec2 pixel) {
    int x = int(pixel.x);
    int y = int(pixel.y);
    int groupRow = x/72+18*(y/48);
    vec4 column = texelFetch(spanTex,ivec2(x%72,groupRow),0);
    vec4 row = texelFetch(spanTex,ivec2(72+y%48,groupRow),0);
    vec4 bits = vec4(0.0);
    for (int i = 0; i<4; i++) {
        bits[i] = float(uint(column[i]) & uint(row[i]));
    }
    return bits;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
