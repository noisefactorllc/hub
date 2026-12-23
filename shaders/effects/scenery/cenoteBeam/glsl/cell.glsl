#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float drift;
uniform float altitude;
uniform float sunbeam;
uniform float clarity;
uniform float caustics;
uniform float ripples;
uniform float foliage;
uniform float mist;
uniform sampler2D plateTex;
uniform sampler2D bankTex;
out vec4 fragColor;

// Pack each bilinear cell into one texel, including its far corner.
// The roof and the submerged rock share this lookup in both eyes.
vec4 draw(vec2 pixel) {
    ivec2 p = ivec2(pixel);
    if (p.y<768) {
        ivec2 q = min(p+ivec2(1),ivec2(767));
        return vec4(texelFetch(plateTex,p,0).x,
                    texelFetch(plateTex,ivec2(q.x,p.y),0).x,
                    texelFetch(plateTex,ivec2(p.x,q.y),0).x,
                    texelFetch(plateTex,q,0).x);
    }
    ivec2 a = min(ivec2(p.x,p.y-768),ivec2(639,575));
    ivec2 b = min(a+ivec2(1),ivec2(639,575));
    return vec4(texelFetch(bankTex,a,0).x,
                texelFetch(bankTex,ivec2(b.x,a.y),0).x,
                texelFetch(bankTex,ivec2(a.x,b.y),0).x,
                texelFetch(bankTex,b,0).x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
