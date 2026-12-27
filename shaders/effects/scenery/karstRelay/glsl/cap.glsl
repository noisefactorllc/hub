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
uniform float sag;
uniform float sunrise;
uniform float overgrowth;
uniform float haze;
uniform float enamel;
uniform float swing;
uniform sampler2D sideTex;
out vec4 fragColor;

// A tile can be discarded if even its closest wall or highest
// roof cannot meet the segment. Include the border for interpolation.
vec4 draw(vec2 pixel) {
    ivec2 base = ivec2(pixel)*8;
    vec2 extent = vec2(-91.0);
    for (int j = 0; j<9; j++) {
        for (int i = 0; i<8; i++) {
            vec4 h = texelFetch(sideTex,ivec2(base.x+i,(base.y+j) & 511),0);
            vec2 wall = vec2(-min(h.x,h.z),max(h.y,h.w));
            extent = max(extent,wall);
        }
    }
    return vec4(extent,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
