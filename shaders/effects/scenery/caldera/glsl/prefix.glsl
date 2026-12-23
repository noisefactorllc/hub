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
uniform float eruption;
uniform float wind;
uniform float charge;
uniform float river;
uniform float shimmer;
uniform float embers;
uniform sampler2D crestTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    int col = int(pixel.x);
    int block = int(pixel.y)*4;
    float h = -100.0;
    vec4 high = vec4(-100.0);
    for (int i = 0; i<32; i++) {
        if (i>=block+4) { break; }
        vec4 a = texelFetch(crestTex,ivec2(col,i),0);
        h = max(h,max(max(a.x,a.y),max(a.z,a.w)));
        if (i>=block) { high[i-block] = h; }
    }
    return high;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
