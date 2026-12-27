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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float wind;
uniform float runnel;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

// The creek crosses the fallen shelf before bending toward the clearing.
float sq(float a) { return a*a; }

float course(float z) {
    return 0.18*z+0.032*z*z/(1.0+0.054*z)+0.37*sin(z*0.91-0.6)-0.38;
}

vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(207.0,32.0))*0.033;
    float seam = fbm(p*1.4);
    float gravel = fbm(p*13.1);
    float x = abs(p.x-course(p.y));
    float shore = x-1.13+(seam-0.5)*0.55+0.21*sin(p.y*1.8);
    float rise = smoothstep(-0.17,1.63,shore);
    float bed = -0.182+0.013*p.y+0.093*(seam-0.5);
    float h = bed+rise*(0.52+0.47*seam);
    h += (gravel-0.41)*(0.079+0.037*rise);
    // Each gravel bar is built from rounded caps sunk in the creek bed.
    vec2 grid = p*vec2(4.21,5.13);
    vec2 cell = floor(grid);
    float cap = 0.0;
    for (int j = 0; j<9; j++) {
        vec2 ij = cell+vec2(float(j%3),float(j/3))-vec2(1.0);
        float seed = hashCell(ivec2(ij));
        vec2 pivot = ij+vec2(0.23)+0.54*vec2(seed,hashCell(ivec2(ij+vec2(73.0))));
        vec2 delta = grid-pivot;
        float shape = max(0.0,sq(0.23+0.43*seed)-dot(delta,delta));
        cap = max(cap,shape);
    }
    h += (0.213*sqrt(cap)-0.016)*(1.0-rise);
    float t = 6.28318530718*fract(time);
    float bend = noise2(p*vec2(4.1,1.71)+vec2(sin(t),cos(t))*0.391);
    float riffle = 0.33+smoothstep(-0.171,0.013,h);
    float bar = noise2(p*vec2(1.37,2.91)+0.36*vec2(cos(t),sin(t)));
    float phase = 9.71*p.y+5.87*bend+1.31*p.x+5.0*t+4.1*bar;
    float crossFlow = 15.7*p.x-8.31*p.y+5.73*bend-3.0*t+5.1*bar;
    float wave = 0.082*runnel+riffle*(0.0027*sin(phase)+0.0019*cos(crossFlow));
    wave += 0.0047*cos(3.7*p.y+0.64*p.x+2.0*t+2.9*bar);
    return vec4(h,wave,gravel,seam);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
