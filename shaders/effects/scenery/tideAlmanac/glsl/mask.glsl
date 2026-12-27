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
uniform sampler2D spanTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    vec2 tile = vec2(64.0,72.0);
    vec2 block = floor(pixel/tile);
    int face = int(block.x)+3*int(block.y);
    vec2 lo = (floor(pixel)-block*tile)*2.0/tile-vec2(1.0);
    vec2 hi = lo+vec2(2.0)/tile;
    vec4 mask = vec4(0.0);
    for (int i = 0; i<4; i++) {
        uint word = 0u;
        for (int j = 0; j<20; j++) {
            vec4 arc = texelFetch(spanTex,ivec2(i*20+j,face),0);
            if (hi.x>=arc.x && hi.y>=arc.y && lo.x<=arc.z && lo.y<=arc.w) {
                word = word | (1u<<uint(j));
            }
        }
        mask[i] = float(word);
    }
    return mask;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
