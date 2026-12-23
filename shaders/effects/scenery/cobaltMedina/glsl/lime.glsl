#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float stroll;
uniform float altitude;
uniform float lanterns;
uniform float cobalt;
uniform float wetness;
uniform float twilight;
uniform float foliage;
out vec4 fragColor;

const float TAU = 6.28318530718;
float sat(float x) { return clamp(x,0.0,1.0); }
float sq(float x) { return x*x; }
float bell(float x) { return exp(-x*x); }
float hash21(ivec2 p) {
    uint a = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    a = (a^(a>>16u))*2246822519u;
    a = (a^(a>>13u))*3266489917u;
    return float(a^(a>>16u))*2.32830643654e-10;
}
// Periodic mineral clumps, chalk flakes, grit and trowel streaks.
float layer(vec2 p, vec2 repeatN) {
    vec2 v = fract(p)*repeatN;
    vec2 a = floor(v);
    vec2 b = a + vec2(1.0);
    b -= step(repeatN,b)*repeatN;
    vec2 f = fract(v);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hash21(ivec2(a)),hash21(ivec2(vec2(b.x,a.y))),f.x),
               mix(hash21(ivec2(vec2(a.x,b.y))),hash21(ivec2(b)),f.x),f.y);
}
vec4 draw(vec2 pixel) {
    vec2 p = pixel / 768.0;
    float w = layer(p,vec2(6.0,8.0));
    vec2 q = p+vec2(0.041*w,0.013*w);
    float a = layer(q,vec2(17.0,21.0));
    float b = layer(q,vec2(42.0,46.0));
    float c = layer(p,vec2(101.0,87.0));
    float d = layer(q,vec2(221.0,239.0));
    float e = hash21(ivec2(floor(pixel)));
    float h = 0.421*w+0.252*a+0.159*b+0.091*c+0.051*d+0.026*e;
    float chip = 0.331*b+0.289*c+0.207*d+0.173*e;
    float fine = 0.43*d+0.57*e;
    float rake = layer(q+vec2(0.001*c),vec2(195.0,11.0));
    return vec4(h,chip,fine,rake);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
