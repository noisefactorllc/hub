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
uniform float rift;
uniform float sunHeight;
uniform float dust;
uniform float wind;
uniform float ash;
uniform float unfold;
uniform float upheaval;
uniform float particles;
uniform float focus;
uniform float aperture;
uniform sampler2D hotTex;
out vec4 fragColor;

// Warm film halation, a wide scattering skirt and a horizontal lens streak.
vec3 hot(ivec2 p, ivec2 hi) {
    return texelFetch(hotTex,clamp(p,ivec2(0),hi),0).rgb;
}

vec4 draw(vec2 pixel) {
    ivec2 dims = ivec2(textureSize(hotTex,0));
    ivec2 hi = dims-ivec2(1);
    ivec2 center = ivec2(pixel);
    vec3 diffuse = vec3(0.0);
    vec3 flare = vec3(0.0);
    float total = 0.0;
    for (int j = -8; j <= 8; j++) {
        for (int i = -8; i <= 8; i++) {
            ivec2 delta = ivec2(i,j);
            float w = 1.0/(1.0+0.24*float(i*i+j*j));
            diffuse += w*hot(center+delta,hi);
            total += w;
        }
    }
    for (int n = 1; n <= 30; n++) {
        ivec2 dx = ivec2(n,0);
        flare += (hot(center+dx,hi)+hot(center-dx,hi))/(1.0+0.006*float(n*n));
    }
    vec3 light = diffuse*vec3(0.141,0.083,0.041)/total+flare*vec3(0.0019,0.0014,0.00086);
    return vec4(light,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
