#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float sunbeams;
uniform float mist;
uniform float foliage;
uniform float water;
uniform float warmth;
uniform sampler2D landTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 base = ivec2(pixel)*8;
    vec2 high = vec2(-4.0);
    for (int y = 0; y<=8; y++) {
        for (int x = 0; x<=8; x++) {
            ivec2 j = ivec2(min(base.x+x,511),(base.y+y)%768);
            vec2 h = texelFetch(landTex,j,0).xy;
            high = max(high,h);
        }
    }
    vec2 top = high;
    if (base.x%32==0 && base.y%32==0) {
        for (int j = 0; j<=32; j++) {
            for (int i = 0; i<=32; i++) {
                ivec2 at = ivec2(min(base.x+i,511),(base.y+j)%768);
                top = max(top,texelFetch(landTex,at,0).xy);
            }
        }
    }
    return vec4(high,top);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
