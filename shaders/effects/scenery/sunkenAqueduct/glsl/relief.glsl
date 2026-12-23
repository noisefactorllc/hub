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
uniform float sunlight;
uniform float ripples;
uniform float mist;
uniform float motes;
uniform float focus;
uniform sampler2D quarryTex;
out vec4 fragColor;

vec3 samplePore(ivec2 p) {
    return texelFetch(quarryTex,(p+ivec2(768))%ivec2(768),0).xyz;
}

vec4 draw(vec2 pixel) {
    ivec2 p = ivec2(pixel);
    vec3 f = samplePore(p);
    float u = samplePore(p+ivec2(1,0)).x-samplePore(p-ivec2(1,0)).x;
    float v = samplePore(p+ivec2(0,1)).x-samplePore(p-ivec2(0,1)).x;
    return vec4(f.yz,vec2(u,v));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
