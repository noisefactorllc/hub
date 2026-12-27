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
uniform float ochre;
uniform float torch;
uniform float karst;
uniform float skylight;
uniform float embers;
uniform float pools;
uniform sampler2D rockTex;
out vec4 fragColor;

// Include the shared edge of each bilinear patch in its parent.
vec4 draw(vec2 pixel) {
    ivec2 base = ivec2(floor(pixel)*4.0);
    vec4 peak = vec4(-9.0);
    for (int j = 0; j<=4; j++) {
        for (int i = 0; i<=4; i++) {
            peak = max(peak,texelFetch(rockTex,ivec2(base.x+i,(base.y+j)%768),0));
        }
    }
    return peak+vec4(0.00002);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
