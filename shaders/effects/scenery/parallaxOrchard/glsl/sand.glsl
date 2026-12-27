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
uniform float sunset;
uniform float storm;
uniform float curl;
uniform float ferrous;
uniform float sway;
uniform float charge;
uniform float buoyancy;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sat(float a) { return clamp(a,0.0,1.0); }

float sweep() { return 6.28318530718*fract(time); }

float tile(vec2 p, float size) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    vec2 a = l-floor(l/size)*size;
    vec2 b = a+vec2(1.0);
    b -= floor(b/size)*size;
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}
float mineral(vec2 p, float size) {
    vec2 v = vec2(p*size/42.0);
    return 0.53*tile(v,size)+0.27*tile(v*2.0,size*2.0)+0.139*tile(v*4.0,size*4.0)+0.061*tile(v*8.0,size*8.0);
}

// Height, wind exposure, iron grains and the electrical fault network.
vec4 draw(vec2 pixel) {
    vec2 p = pixel*42.0/768.0-vec2(21.0,0.0);
    float t = sweep();
    float stria = 6.28318531*fract(p.y/42.0);
    float a = mineral(p,4.0);
    vec2 q = p+vec2(1.19*a,0.671*a);
    float dune = sin(p.x*1.34639685+stria*7.0+cos(p.x*1.64559615+stria*3.0)+a*4.17);
    float lift = tile(q*0.57142857,24.0);
    float path = abs(mineral(q,13.0)-0.417);
    float crest = sat(0.531*dune+0.469*lift);
    float wire = 1.0-smoothstep(0.007,0.031,path);
    float grain = tile(p*6.0,252.0);
    float height = (a-0.51)*1.07+dune*0.204+0.237*lift-0.139+0.019*grain;
    float spines = smoothstep(0.57,0.841,crest)*pow(grain,4.31);
    height += (0.038+0.113*ferrous)*spines-0.017*wire;
    return vec4(height,crest,spines,wire);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
