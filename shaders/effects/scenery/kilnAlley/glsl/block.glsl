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
uniform sampler2D bedTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 p = ivec2(pixel);
    ivec2 q = min(p+ivec2(1),ivec2(383,1535));
    return vec4(texelFetch(bedTex,p,0).x,texelFetch(bedTex,ivec2(q.x,p.y),0).x,
                texelFetch(bedTex,ivec2(p.x,q.y),0).x,texelFetch(bedTex,q,0).x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
