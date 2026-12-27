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
uniform float scan;
uniform float ion;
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

float fbm4(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}
float ridge(float d, float w) { return exp(-sq(d/w)); }
float flank(float x) { return mix(-1.0,1.0,step(0.0,x)); }
vec3 safeUnit(vec3 p) { return p*inversesqrt(max(1.0e-12,dot(p,p))); }

float loopTime() { return 6.28318530718*fract(time); }

// A leader is parameterized along its chord. Displace only across
// that chord so that the channel remains single-valued in its own frame.
vec2 flashPath(vec2 a, vec2 b, float id, float u) {
    vec2 dir = b-a;
    vec2 m = vec2(-dir.y,dir.x);
    float t = loopTime();
    vec2 wind = vec2(cos(t+id),sin(t+id));
    float v = 0.0;
    float rate = 4.171;
    float scale = 0.149;
    for (int j = 0; j<8; j++) {
        vec2 p = vec2(u*rate,2.109*id+11.3*float(j))+wind*0.231;
        v += (noise2(p)-0.5)*scale;
        rate *= 2.247;
        scale *= 0.543;
    }
    return a+dir*u+m*(v*smoothstep(0.0,0.131,u)*(1.0-smoothstep(0.89,1.0,u)));
}
vec4 draw(vec2 pixel) {
    int id = int(pixel.y);
    float f = float(id);
    float u = floor(pixel.x)/767.0;
    vec2 start = vec2(0.523,0.537);
    vec2 tip = vec2(0.606,0.046);
    vec2 a = start;
    vec2 b = tip;
    float width = 1.0;
    if (id==1) { b = vec2(0.071,0.196); width = 0.81; }
    if (id==2) { a = flashPath(start,tip,0.0,0.263); b = vec2(0.872,0.237); width = 0.47; }
    if (id==3) { a = flashPath(start,tip,0.0,0.493); b = vec2(0.408,0.131); width = 0.47; }
    if (id==4) { a = flashPath(start,tip,0.0,0.764); b = vec2(0.711,0.155); width = 0.31; }
    if (id>=5 && id<10) {
        a = flashPath(start,vec2(0.071,0.196),1.0,0.151+0.164*(f-5.0));
        b = vec2(0.157,0.561);
        if (id==6) { b = vec2(0.314,0.223); }
        if (id==7) { b = vec2(0.166,0.492); }
        if (id==8) { b = vec2(0.172,0.121); }
        if (id==9) { b = vec2(-0.041,0.28); }
        width = 0.351;
    }
    if (id==10) { a = vec2(-0.018,0.247); b = vec2(-0.031,0.012); width = 0.617; }
    if (id==11) { a = flashPath(vec2(-0.018,0.247),vec2(-0.031,0.012),10.0,0.431); b = vec2(-0.139,0.113); width = 0.31; }
    if (pixel.x>=768.0) { return vec4(a,b); }
    return vec4(flashPath(a,b,f,u),width,hashCell(ivec2(vec2(f,floor(173.0*u)))));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
