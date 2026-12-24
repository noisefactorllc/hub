#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform sampler2D lightTex;
uniform sampler2D faceTex;
out vec4 fragColor;

// The guide stands still in the court and looks along the water.
// The right half of the light is for faces that are too narrow for the guide.
// There all stone of the banks receives light as a riser does, and all stone of
// the quay as the side of a step does.
bool narrow = false;
ivec2 receiver = ivec2(-1);
ivec2 nm_gi_size() { return textureSize(faceTex,0); }
vec4 nm_gi_texel(ivec2 p) {
    ivec2 q = p;
    if (narrow) { q.x += textureSize(lightTex,0).x-textureSize(faceTex,0).x; }
    return texelFetch(lightTex,q,0);
}
vec3 nm_gi_normal(ivec2 p) {
    vec4 face = texelFetch(faceTex,p,0);
    if (narrow && (receiver.x<0 || (p.x==receiver.x && p.y==receiver.y))) {
        if (face.w>0.5) { return vec3(2*p.x<nm_gi_size().x ? 1.0 : -1.0,0.0,0.0); }
        return vec3(0.0,0.0,-1.0);
    }
    return face.xyz;
}
bool nm_gi_parallel() { return false; }
vec3 nm_gi_forward() { return vec3(0.0,-0.358368,0.93358); }
vec3 nm_gi_right() { return vec3(1.25,0.0,0.0); }
vec3 nm_gi_up() { return vec3(0.0,1.026938,0.394205); }
#include "shared/gi.glsl"

void main() {
    ivec2 p = ivec2(gl_FragCoord.xy);
    if (p.x>=nm_gi_size().x) {
        p.x -= nm_gi_size().x;
        narrow = true;
    }
    if (FILTER_STEP == 0) {
        receiver = p;
        fragColor = nm_gi_gather(p,50.0);
    }
    else { fragColor = nm_gi_filter(p,FILTER_STEP); }
}
