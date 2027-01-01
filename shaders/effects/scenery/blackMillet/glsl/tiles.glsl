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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float wind;
uniform float ember;
uniform sampler2D clumpTex;
out vec4 fragColor;

// The page list changes per tile, not per ray. Split it between channels
// so every occupancy bit survives the float texture round trip.
vec4 draw(vec2 pixel) {
    ivec2 tile = ivec2(pixel);
    uvec2 pages = uvec2(0u);
    for (int g = 0; g<40; g++) {
        uvec4 x = uvec4(texelFetch(clumpTex,ivec2(tile.x,140+g),0));
        uvec4 y = uvec4(texelFetch(clumpTex,ivec2(96+tile.y,140+g),0));
        if (any(notEqual(x & y,uvec4(0u)))) {
            pages[g/20] |= 1u<<uint(g%20);
        }
    }
    return vec4(float(pages.x),float(pages.y),0.0,0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
