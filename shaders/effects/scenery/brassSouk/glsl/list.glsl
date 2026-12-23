#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float sway;
uniform float altitude;
uniform float lanterns;
uniform float sunbeams;
uniform float brass;
uniform float incense;
uniform float glaze;
uniform sampler2D gridTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 tile = ivec2(pixel);
    uint bits = 0u;
    for (int k = 0; k<24; k++) {
        vec4 mask = texelFetch(gridTex,tile+ivec2(64*k,0),0);
        if (dot(mask,vec4(1.0))>0.5) { bits = bits | (1u<<uint(k)); }
    }
    return vec4(float(bits),0.0,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
