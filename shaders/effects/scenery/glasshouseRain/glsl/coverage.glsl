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
uniform float rain;
uniform float lanterns;
uniform float humidity;
uniform float motes;
uniform float focus;
uniform sampler2D extentTex;
out vec4 fragColor;

// Each channel is a set of leaf indices, stored as exact integers.
// The projected intervals are reused for every pixel of the aisle.
vec4 draw(vec2 px) {
    int row = int(px.y);
    int channel = row%5;
    int y = 3*(row/5)+clamp(channel-1,0,2);
    int ix = int(px.x);
    vec4 bits = vec4(0.0);
    for (int j = 0; j < 4; j++) {
        uint word = 0u;
        for (int k = 0; k < 24; k++) {
            vec4 b = texelFetch(extentTex,ivec2(j*24+k,y),0);
            vec2 span = b.xy;
            if (channel > 0 && channel != 3) { span = b.zw; }
            if (float(ix)+1.001 >= span.x*384.0 && float(ix)-0.001 <= span.y*384.0) {
                word = word | (1u << uint(k));
            }
        }
        bits[j] = float(word);
    }
    return bits;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
