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
uniform float wind;
uniform float spray;
uniform float daylight;
uniform float caustics;
uniform float breakers;
uniform float cloudsHigh;
uniform float focus;
uniform sampler2D seaTex;
out vec4 fragColor;

// A bilinear patch has no interior maximum above its corner heights.
// Bound each block both with and without the near breaking crest.
vec4 draw(vec2 pixel) {
    ivec2 origin = ivec2(pixel)*8;
    vec2 high = vec2(-1.0);
    for (int j = 0; j<=8; j++) {
        for (int i = 0; i<=8; i++) {
            ivec2 at = (origin+ivec2(i,j))%ivec2(768,512);
            vec4 h = texelFetch(seaTex,at,0);
            high = max(high,vec2(h.x,h.x+0.271*h.w));
        }
    }
    return vec4(high,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
