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
uniform float energy;
uniform float transit;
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

    float bed = 0.21*bank*(0.21+1.49*sq(slope))+0.19*(field-0.51);

    return bed;

}

vec4 draw(vec2 pixel) {
    // Share the elevation field between tracing, shading and contact tests.
    vec2 p = (pixel-vec2(320.0,86.0))*0.084;
    float t = fract(time)*6.28318530718;
    float h = heightAt(p,t);
    return vec4(h,0.0,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
