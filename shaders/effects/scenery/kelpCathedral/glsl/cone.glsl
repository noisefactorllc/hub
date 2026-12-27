#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float surge;
uniform float altitude;
uniform float sunrays;
uniform float kelpGlow;
uniform float clarity;
uniform float school;
uniform float plankton;
uniform sampler2D cellTex;
uniform sampler2D crestTex;
out vec4 fragColor;

// Bound each bilinear facet of the reef and the moving air-water boundary.
vec4 draw(vec2 pixel) {
    ivec2 a = ivec2(pixel)*8;
    float bed = -11.0;
    float ceiling = 11.0;
    for (int i = 0; i<64; i++) {
        ivec2 u = a+ivec2(i%8,i/8);
        vec4 w = texelFetch(crestTex,u,0);
        ceiling = min(ceiling,min(min(w.x,w.z),min(w.y,w.w)));
        if (a.x<336 && a.y<504) {
            vec4 r = texelFetch(cellTex,u,0);
            bed = max(bed,max(max(r.x,r.z),max(r.y,r.w)));
        }
    }
    return vec4(bed+0.0001,9.4+2.66666667*ceiling-0.0001,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
