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
uniform float sunlight;
uniform float flowers;
uniform float wind;
uniform float clouds;
uniform float chop;
uniform sampler2D sprigBinsTex;
out vec4 fragColor;

// One bit per group of sprigs, in the same order as depth testing.
// Camera and sunlight bins are independent rows of the same surface.
vec4 draw(vec2 pixel) {
    ivec2 tile = ivec2(pixel);
    uint low = 0u;
    uint high = 0u;
    for (int g = 0; g<41; g++) {
        vec4 words = texelFetch(sprigBinsTex,tile+ivec2(g*64,0),0);
        if (dot(words,vec4(1.0))<0.5) { continue; }
        if (g<17) { low |= 1u<<uint(g); }
        else { high |= 1u<<uint(g-17); }
    }
    return vec4(float(low),float(high),0.0,0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
