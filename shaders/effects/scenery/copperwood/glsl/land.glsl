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
uniform float spread;
uniform float twist;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float heightAt(vec2 p, float t) {
    float slope = fbm(p*0.32);
    float cut = abs(p.x-1.37*sin(0.31*p.y+0.4));
    float bank = smoothstep(0.67,4.6,cut+0.67*(slope-0.5));
    float field = fbm(p*1.07+vec2(3.79));

    float pad = fbm(p*3.17+vec2(1.73*field));
    float bed = 0.82*bank*(0.21+1.49*sq(slope))+0.67*(field-0.51);
    float lump = smoothstep(0.43,0.84,pad);
    float rise = 0.47*exp(-0.49*sq(p.x+2.7)-0.23*sq(p.y-3.4));
    float ridge = 0.67*exp(-sq(p.y-3.1)*2.1-sq(p.x+1.17)*0.72);
    float stone = 0.71*exp(-sq(p.y-1.82)*5.7-sq(p.x+1.83)*3.3);
    return ridge+stone+(bed+0.223*lump)*smoothstep(0.49,2.31,length(p))+rise;
}

vec4 draw(vec2 pixel) {
    // Share the elevation field between tracing, shading and contact tests.
    vec2 p = (pixel-vec2(320.0,86.0))*0.084;
    float t = fract(time)*6.28318530718;
    float h = heightAt(p,t);
    vec2 wideP = (pixel-vec2(320.0,256.0))*0.34+vec2(0.0,9.0);
    return vec4(h,heightAt(wideP,t),0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
