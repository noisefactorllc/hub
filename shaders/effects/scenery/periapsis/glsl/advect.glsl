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
uniform float inclination;
uniform float bank;
uniform float eclipse;
uniform float shear;
uniform float ice;
uniform float debris;
uniform float focus;
uniform float corona;
uniform float halo;
uniform sampler2D flowTex;
out vec4 fragColor;

vec4 cell(ivec2 pos) {
    return texelFetch(flowTex,pos & ivec2(511,127),0);
}

vec2 velocity(vec2 p) {
    ivec2 q = ivec2(floor(p));
    vec2 f = fract(p);
    return mix(mix(cell(q).xy,cell(q+ivec2(1,0)).xy,f.x),
               mix(cell(q+ivec2(0,1)).xy,cell(q+ivec2(1,1)).xy,f.x),f.y);
}

// Semi-Lagrangian velocity advection with midpoint backtracing and a
// small explicit viscosity. Pressure uses the preceding step as a guess.
vec4 draw(vec2 pixel) {
    ivec2 q = ivec2(pixel);
    vec4 c = cell(q);
    vec4 l = cell(q-ivec2(1,0));
    vec4 r = cell(q+ivec2(1,0));
    vec4 b = cell(q-ivec2(0,1));
    vec4 t = cell(q+ivec2(0,1));

    vec2 departure = vec2(q)-velocity(vec2(q)-0.5*c.xy);
    vec2 diffusion = l.xy+r.xy+b.xy+t.xy-4.0*c.xy;
    return vec4(velocity(departure)+0.045*diffusion,0.0,c.w);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
