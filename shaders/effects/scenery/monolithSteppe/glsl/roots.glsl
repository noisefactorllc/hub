#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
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
uniform sampler2D landTex;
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

float wave() { return 6.28318530718*fract(time); }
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

vec4 soil(vec2 p) {
    vec2 q = vec2(clamp(p.x*24.0+383.5,0.0,766.998),fract(p.y/24.0)*576.0-0.5);
    vec2 f = fract(q);
    ivec2 a = ivec2(floor(q));
    a.y = (a.y+576)%576;
    ivec2 b = ivec2(a.x+1,(a.y+1)%576);
    vec4 u = mix(texelFetch(landTex,a,0),texelFetch(landTex,ivec2(b.x,a.y),0),f.x);
    vec4 v = mix(texelFetch(landTex,ivec2(a.x,b.y),0),texelFetch(landTex,b,0),f.x);
    return mix(u,v,f.y);
}

// Stagger neighboring stands. Their root, height, illumination and
// wind lean remain attached to the slope when the camera wraps.
vec4 draw(vec2 pixel) {
    vec2 id = floor(pixel);
    float row = id.y;
    float z = (row+0.193+0.617*hashCell(ivec2(vec2(row,73.0))))/5.0;
    float seed = hashCell(ivec2(id));
    float x = (id.x-31.5)*0.5+0.359*(seed-0.5);
    vec4 f = soil(vec2(x,z));
    float key = hashCell(ivec2(id+vec2(713.0,123.0)));
    float tall = sat(0.51*f.w+0.531*f.y+0.291*key-0.11);
    float size = (0.241+0.389*tall*tall+0.071*key)*smoothstep(0.031,0.621,f.y+0.137*key);
    float t = wave();
    float gust = 0.37+0.59*sin(3.0*t+0.713*x-5.0*cp(z))+0.37*cos(2.0*t-0.331*x+9.0*cp(z));
    float lean = 0.937+0.591*wind*gust+0.871*(seed-0.491);
    return vec4(f.x-0.017,size,f.z,lean);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
