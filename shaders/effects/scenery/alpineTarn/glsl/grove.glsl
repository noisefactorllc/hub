#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float alpenglow;
uniform float snow;
uniform float clarity;
uniform float ripples;
uniform float mist;
uniform sampler2D bedTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float wrapMod(float x, float m) { return x - m * floor(x / m); }

#include "shared/sceneryHash.glsl"

float tarnCenterX(float z) {
    float a = z*(TAU/PERIOD_Z);
    return 0.62*sin(a)-0.28*cos(2.0*a+0.7);
}

vec4 bedSurvey(vec2 xz) {
    float u = clamp((xz.x+14.4)/0.045-0.5,0.0,638.999);
    float v = clamp(wrapMod(xz.y/0.0375-0.5,640.0),0.0,639.99994);
    int ix = int(u);
    int iy = int(v);
    int jy = (iy+1)%640;
    return mix(mix(texelFetch(bedTex,ivec2(ix,iy),0),texelFetch(bedTex,ivec2(ix+1,iy),0),fract(u)),
               mix(texelFetch(bedTex,ivec2(ix,jy),0),texelFetch(bedTex,ivec2(ix+1,jy),0),fract(u)),fract(v));
}

// Seed the banks in world space. The terrain sample under each trunk is
// shared by the reflected and direct rays, including across the loop seam.
vec4 draw(vec2 pixel) {
    vec2 cell = floor(pixel)-vec2(9.0,0.0);
    float a = nm_scenery_hash(ivec2(roundEven((cell+vec2(18.14,0.73))*100.0)));
    float b = nm_scenery_hash(ivec2(roundEven((cell*vec2(3.71,6.13)+vec2(0.7,0.31))*100.0)));
    float c = nm_scenery_hash(ivec2(roundEven((cell.yx+vec2(12.7,9.21))*100.0)));
    vec2 pos = (cell+vec2(0.25)+vec2(a,b)*0.50)*1.5;
    float y = bedSurvey(pos).x;
    float bank = abs(pos.x-tarnCenterX(pos.y));
    float cluster = nm_scenery_noise(vec2(abs(pos.x)*0.52,0.21*pos.y));
    float h = (1.3+3.25*c)*(0.64+0.66*cluster);
    if (bank<5.84 || y<0.18 || c<0.20+0.18*a || (bank<7.3 && b<0.52)) { return vec4(0.0); }
    return vec4(pos.x,y-0.17,pos.y,h);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
