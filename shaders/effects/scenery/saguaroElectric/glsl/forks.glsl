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
uniform float lightning;
uniform float rain;
uniform float spines;
uniform float wind;
uniform float blossoms;
uniform float petals;
uniform float focus;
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

float tau() { return 6.28318530718*fract(time); }

float forkX() { return 0.335+0.077*sin(tau())+0.116*(cos(tau())-1.0); }

// Each secondary channel starts at a sample of the parent. Evaluate
// the geometry once per elevation instead of once per sky fragment.
float crack(float y, float id) {
    return fbm(vec2(y*16.71+id*4.73,67.41*id+0.251*sin(tau())));
}
float leader(float y) {
    return forkX()+0.086*y+0.096*(crack(y,0.0)-0.5)+0.0191*(noise2(vec2(63.1*y,3.1))-0.5)+0.0067*(noise2(vec2(163.1*y,6.7))-0.5);
}
vec4 draw(vec2 pixel) {
    float h = (pixel.y-0.5)/1248.0;
    float i = floor(pixel.x);
    float r = hashCell(ivec2(vec2(i,5.0)));
    float s = hashCell(ivec2(vec2(i,13.5)));
    float k = hashCell(ivec2(vec2(i,21.3)));
    float side = 4.0*fract(i*0.5)-1.0;
    float y = 0.137+0.299*r;
    float len = 0.049+0.151*s;
    float v = (y-h)/len;
    float x = leader(y);
    float jitter = 0.181*(crack(h,i)-crack(y,i));
    float bend = side*len*(0.51+1.46*k);
    float u = x+bend*v+jitter;
    float gain = smoothstep(-0.011,0.021,v)*(1.0-smoothstep(0.28,1.0,v));
    if (i == 0.0) { return vec4(leader(h),1.0,0.0,0.0); }
    float small = (u-x)*1.39-0.141*(crack(h,i+6.0)-crack(y,i+6.0));
    return vec4(u,gain,x+small,gain*0.21);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
