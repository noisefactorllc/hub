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
uniform float icebergs;
uniform float glacierBlue;
uniform float ripples;
uniform float twilight;
uniform float warmth;
uniform sampler2D stonesTex;
out vec4 fragColor;

// Adjacent maxima share boundary nodes. Wrap the last column across
// the shore so a wet pebble on the loop seam can still occlude a ray.
vec4 draw(vec2 pixel) {
    ivec2 base = ivec2(pixel)*8;
    float hi = -100.0;
    for (int y = 0; y <= 8; y++) {
        for (int x = 0; x <= 8; x++) {
            ivec2 v = ivec2((base.x+x)%1536,min(319,base.y+y));
            hi = max(hi,texelFetch(stonesTex,v,0).x);
        }
    }
    return vec4(hi);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
