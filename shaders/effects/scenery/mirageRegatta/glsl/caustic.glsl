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
uniform float wind;
uniform float spray;
uniform float daylight;
uniform float caustics;
uniform float breakers;
uniform float cloudsHigh;
uniform float focus;
uniform sampler2D seaTex;
out vec4 fragColor;

// Follow refracted ray bundles onto two receiver depths. Measure
// compression of the footprint in both axes, regularizing folded rays.
vec2 bend(ivec2 cell) {
    ivec2 size = ivec2(768,512);
    vec2 slope = texelFetch(seaTex,(cell+size)%size,0).yz;
    return slope*(0.271+0.031*wind);
}
float convergence(ivec2 at, float depth) {
    ivec2 p = at;
    for (int i = 0; i<3; i++) {
        vec2 shift = bend(p)*depth*64.0;
        p = at-ivec2(floor(shift+vec2(0.5)));
    }
    ivec2 d = ivec2(2,0);
    vec2 u = vec2(1.0,0.0)+(bend(p+d)-bend(p-d))*depth*16.0;
    vec2 v = vec2(0.0,1.0)+(bend(p+d.yx)-bend(p-d.yx))*depth*16.0;
    float jac = abs(u.x*v.y-u.y*v.x);
    vec2 miss = vec2(p-at)+bend(p)*depth*64.0;
    return (0.117+0.883*exp(-0.21*dot(miss,miss)))/(0.183+jac);
}
vec4 draw(vec2 pixel) {
    ivec2 p = ivec2(pixel);
    float a = convergence(p,0.619);
    float b = convergence(p,1.071);
    return vec4(a,b,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
