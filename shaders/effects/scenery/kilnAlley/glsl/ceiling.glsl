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
uniform float heat;
uniform float glaze;
uniform float focus;
uniform float motes;
uniform sampler2D blockTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 lo = ivec2(pixel)*8;
    float top = -11.0;
    for (int j = 0; j<64; j++) {
        vec4 h = texelFetch(blockTex,lo+ivec2(j%8,j/8),0);
        top = max(top,max(max(h.x,h.y),max(h.z,h.w)));
    }
    return vec4(top+0.0001);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
