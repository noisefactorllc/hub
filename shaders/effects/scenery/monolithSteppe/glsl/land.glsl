#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float sunlight;
uniform float clouds;
uniform float wind;
uniform float lichen;
uniform float haze;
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

float fbm4Clean(vec2 p) {
    float s = 0.0;
    float a = 0.50;
    vec2 q = p;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2(13.7, 9.3);
        a *= 0.50;
    }
    return s;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float bell(float x) { return exp(-x*x); }
float cp(float q) { return 6.28318530718*fract(q/24.0); }
float tile(vec2 p, vec2 count) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    vec2 a = l-count*floor((l+vec2(0.5))/count);
    vec2 b = a+vec2(1.0);
    b -= count*floor((b+vec2(0.5))/count);
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}

float hill(vec2 p) {
    float a = cp(p.y);
    float ridge = 0.261*cos(0.217*p.x+0.361*sin(a)-1.03);
    float swell = 0.121*sin(a+0.431*p.x)+0.091*cos(2.0*a-0.131*p.x);
    return ridge+swell-0.061+0.153*min(0.0,p.x*0.337+1.23)+0.137*bell((p.x-2.491)*0.49);
}

vec3 sun() { return normalize(vec3(-0.09,0.099,1.0)); }
// Pillars, lintel and the curving line of freestanding stones.
// Each anchor is a world-space foot, height is measured from the turf.
vec4 anchor(int index) {
    if (index==0) { return vec4(5.99,6.83,3.731,0.69); }
    if (index==1) { return vec4(4.937,10.073,3.453,0.619); }
    if (index==2) { return vec4(5.464,8.452,0.793,2.327); }
    if (index==3) { return vec4(3.891,13.161,2.961,0.459); }
    if (index==4) { return vec4(3.019,15.87,2.221,0.337); }
    if (index==5) { return vec4(2.357,18.39,2.731,0.331); }
    if (index==6) { return vec4(1.677,20.131,2.281,0.291); }
    if (index==7) { return vec4(1.041,22.373,2.133,0.287); }
    if (index==8) { return vec4(0.717,23.871,1.671,0.257); }
    if (index==9) { return vec4(6.831,17.913,2.16,0.411); }
    if (index==10) { return vec4(3.373,19.691,0.693,0.61); }
    if (index==11) { return vec4(2.771,10.411,0.237,0.421); }
    if (index==12) { return vec4(4.331,6.931,0.191,0.337); }
    return vec4(1.071,16.71,0.297,0.459);
}

// The same strip of earth feeds root placement, contact shadows and
// terrain shading. The soft shadow penumbra widens away from the foot.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(384.0,0.0))/24.0;
    float a = cp(p.y);
    float wild = tile(p*0.5,vec2(64.0,12.0));
    float tufts = tile(p*1.5+vec2(0.21*wild),vec2(192.0,36.0));
    float soil = tile(p*4.0+vec2(0.391*tufts),vec2(512.0,96.0));
    float grit = tile(p*11.0,vec2(1024.0,264.0));
    float y = hill(p)+0.119*(wild-0.51)+0.067*(tufts-0.5)+0.041*(soil-0.5)+0.013*(grit-0.5);
    float lit = 1.0;
    float freeSoil = 1.0;
    for (int i = 0; i<14; i++) {
        if (i==2) { continue; }
        vec4 b = anchor(i);
        vec2 r = p-b.xy;
        r.y -= 24.0*floor(r.y/24.0+0.75);
        if (abs(r.x)>3.491 || r.y>2.411 || r.y< -17.0) { continue; }
        float dist = length(vec2(r.x,0.91*r.y));
        float radius = 0.917*b.w;
        float gap = dist-radius;
        float run = clamp(-r.y,0.0,17.0);
        float sh = length(r+sun().xz*run)-0.93*radius;
        float s = 0.093+0.027*run;
        float occlude = smoothstep(-s,s,sh);
        lit *= mix(1.0,occlude,(1.0-smoothstep(0.611,1.173,(run*sun().y+y-hill(b.xy))/b.z))*(1.0-smoothstep(11.0,17.0,run)));
        freeSoil = min(freeSoil,smoothstep(-0.161,0.83,gap));
        lit *= 0.43+0.57*smoothstep(-0.16,0.43,gap);
        y += 0.061*bell(gap*3.37);
    }
    float track = abs(p.x-3.719+1.591*cos(a+1.733)+0.31*sin(3.0*a)+0.511*(wild-0.51));
    float meadow = smoothstep(0.14,0.611,0.519*wild+0.33*tufts+0.211*soil+0.161*grit);
    meadow *= 1.0-0.77*bell(track*1.871);
    return vec4(y,meadow*freeSoil,lit,0.31*wild+0.391*tufts+0.19*soil+0.11*grit);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
