#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform highp sampler2D lightTex;
uniform highp sampler2D faceTex;
out vec4 fragColor;

// The guide is in stone space. Its screen right is along the canal.
const float BAY_LENS = 1.5;
ivec2 nm_gi_size() { return textureSize(lightTex,0); }
vec4 nm_gi_texel(ivec2 p) { return texelFetch(lightTex,p,0); }
vec3 nm_gi_normal(ivec2 p) { return texelFetch(faceTex,p,0).xyz; }
bool nm_gi_parallel() { return false; }
vec3 nm_gi_forward() { return vec3(-1.0,0.0,0.0); }
vec3 nm_gi_right() { return vec3(0.0,0.0,BAY_LENS); }
vec3 nm_gi_up() { return vec3(0.0,BAY_LENS,0.0); }
#include "shared/gi.glsl"

void main() {
    ivec2 p = ivec2(gl_FragCoord.xy);
    if (FILTER_STEP == 0) { fragColor = nm_gi_gather(p,6.0); }
    else { fragColor = nm_gi_filter(p,FILTER_STEP); }
}
