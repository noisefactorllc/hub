#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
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

vec4 landAt(vec2 p) {
    vec2 uv = vec2(p.x/(2.619*(p.y+4.0))+0.5,log(max(0.0001,1.0+p.y/4.0))/2.917);
    vec2 px = clamp(uv*vec2(1024.0,704.0)-vec2(0.5),vec2(0.0),vec2(1022.999,702.999));
    ivec2 i = ivec2(px);
    vec2 f = fract(px);
    return mix(mix(texelFetch(landTex,i,0),texelFetch(landTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(landTex,i+ivec2(0,1),0),texelFetch(landTex,i+ivec2(1,1),0),f.x),f.y);
}
// All stations are surveyed against the same wet ground as their footings.
vec4 draw(vec2 pixel) {
    int d = int(pixel.y);
    float t = loopTime();
    vec2 base = vec2(-6.141,13.91);
    float radius = 4.697;
    float yaw = 0.941;
    float elevation = 0.512;
    if (d==1) { base = vec2(-25.33,32.71); radius = 3.721; yaw = 1.279; elevation = 0.583; }
    if (d==2) { base = vec2(1.337,31.961); radius = 2.987; yaw = 0.784; elevation = 0.561; }
    if (d==3) { base = vec2(6.985,25.89); radius = 3.57; yaw = 0.733; elevation = 0.691; }
    if (d==4) { base = vec2(21.14,39.71); radius = 3.029; yaw = 0.427; elevation = 0.573; }
    if (d==5) { base = vec2(37.49,48.11); radius = 2.831; yaw = 0.337; elevation = 0.639; }
    float phase = float(d)*1.217;
    float elev = elevation+0.231*(scan-0.53)+0.073*sin(t+phase)+0.023*cos(2.0*t-phase);
    float a = yaw+0.193*(scan-0.53)+0.059*cos(t+phase);
    vec3 axis = vec3(sin(a)*cos(elev),sin(elev),-cos(a)*cos(elev));
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),axis));
    float y = landAt(base).r;
    vec3 origin = vec3(base.x,y,base.y);
    vec3 hub = origin+vec3(0.0,1.093*radius,0.0)+axis*radius*0.131;
    if (pixel.x<1.0) { return vec4(hub,radius); }
    if (pixel.x<2.0) { return vec4(axis,0.753*radius); }
    if (pixel.x<3.0) { return vec4(right,y); }
    return vec4(origin,0.316*radius);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
