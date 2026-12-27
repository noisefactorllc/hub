#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float veil;
uniform float motes;
uniform float focus;
uniform float spines;
uniform float swell;
uniform sampler2D landTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

vec4 draw(vec2 pixel) {
    ivec2 base = ivec2(pixel)*8;
    vec2 high = vec2(-4.0);
    for (int y = 0; y<=8; y++) {
        for (int x = 0; x<=8; x++) {
            ivec2 j = min(base+ivec2(x,y),ivec2(639,511));
            vec2 h = texelFetch(landTex,j,0).xy;
            high = max(high,h);
        }
    }
    vec2 index = floor(pixel);
    vec2 shift = vec2(hashCell(ivec2(index)),hashCell(ivec2(index+vec2(57.0))));
    vec2 root = index*8.0+vec2(3.27)+1.46*shift;
    ivec2 tile = ivec2(root);
    vec2 f = fract(root);
    float h0 = mix(texelFetch(landTex,tile,0).x,texelFetch(landTex,tile+ivec2(1,0),0).x,f.x);
    float h1 = mix(texelFetch(landTex,tile+ivec2(0,1),0).x,texelFetch(landTex,tile+ivec2(1),0).x,f.x);
    float h = mix(h0,h1,f.y);
    vec2 p = (root-vec2(319.5,85.5))*0.084;
    float amp = 0.0;
    if (p.x< -0.83 && p.x> -5.91 && p.y>0.98 && p.y<10.51 && h>0.057 && h<1.47) {
        amp = 0.15+0.259*shift.x;
    }
    return vec4(high,h,amp);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
