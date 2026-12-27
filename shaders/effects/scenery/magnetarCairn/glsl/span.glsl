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
uniform float umbra;
uniform float storm;
uniform float corona;
uniform float current;
uniform float flux;
uniform float lift;
uniform float mercury;
uniform float roughness;
uniform float dustfall;
uniform float focus;
uniform sampler2D crestTex;
out vec4 fragColor;

// Each angular interval stores upper bounds for successive radial spans.
// Combine both section endpoints so the bound also covers interpolation.
vec4 draw(vec2 pixel) {
    int x = min(1535,int(pixel.x));
    vec4 result = vec4(0.0);
    float height = -128.0;
    for (int j = 0; j<4; j++) {
        for (int i = 0; i<8; i++) {
            ivec2 p = ivec2(x,j*8+i);
            height = max(height,max(texelFetch(crestTex,p,0).w,texelFetch(crestTex,ivec2((x+1)%1536,p.y),0).w));
        }
        result[j] = height;
    }
    return result;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
