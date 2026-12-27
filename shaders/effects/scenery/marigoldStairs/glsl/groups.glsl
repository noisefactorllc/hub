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
uniform float turquoise;
uniform float sunlight;
uniform float focus;
uniform float motes;
uniform sampler2D binsTex;
out vec4 fragColor;

// Each bit names a nonempty rig group in this real or reflected tile.
vec4 draw(vec2 pixel) {
    ivec2 cell = ivec2(pixel);
    uint groups = 0u;
    for (int j = 0; j<21; j++) {
        vec4 words = texelFetch(binsTex,cell+ivec2(j*56,0),0);
        if (dot(words,vec4(1.0))>0.5) { groups = groups | (1u<<uint(j)); }
    }
    return vec4(float(groups),0.0,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
