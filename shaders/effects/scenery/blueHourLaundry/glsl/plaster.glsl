#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float wind;
uniform float lamps;
uniform float wetness;
uniform float twilight;
uniform float focus;
uniform float motes;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Store local recession, exposed aggregate, grain and lime density.
// Wrap the lattice corners to preserve continuous derivatives at the seam.
float limeField(vec2 uv, float steps) {
    vec2 i = fract(uv)*steps;
    vec2 f = fract(i);
    vec2 lo = floor(i);
    vec2 hi = lo+vec2(1.0);
    if (hi.x>=steps) { hi.x = 0.0; }
    if (hi.y>=steps) { hi.y = 0.0; }
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(lo)),hashCell(ivec2(vec2(hi.x,lo.y))),f.x),
               mix(hashCell(ivec2(vec2(lo.x,hi.y))),hashCell(ivec2(hi)),f.x),f.y);
}
vec4 draw(vec2 pixel) {
    vec2 p = pixel/448.0;
    float a = limeField(p,8.0);
    float b = limeField(p.yx+vec2(a*0.051),18.0);
    float c = limeField(p+vec2(0.012*b),42.0);
    float d = limeField(p+vec2(0.003*c),97.0);
    float e = limeField(p,231.0);
    float f = hashCell(ivec2(floor(pixel)));
    float frost = 0.31*a+0.29*b+0.169*c+0.12*d+0.067*e+0.044*f;
    float scale = smoothstep(0.622,0.653,frost);
    float vein = abs(b+0.22*c+0.13*d+0.046*e-0.715);
    float split = (1.0-smoothstep(0.001,0.026,vein))*smoothstep(0.47,0.81,a);
    float grit = 0.41*d+0.36*e+0.23*f;
    float depth = 0.109*a+0.13*c+0.068*d+0.043*e+0.039*f+scale*(0.246+0.302*grit)+0.18*split;
    return vec4(depth,scale,grit,frost);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
