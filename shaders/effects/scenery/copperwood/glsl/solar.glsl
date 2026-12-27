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
uniform float spread;
uniform float twist;
uniform highp sampler2D poseTex;
uniform highp sampler2D boundsTex;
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



vec3 sun() { return normalize(vec3(0.61,0.578,1.0)); }
// A split outer lip and a narrow petiole share one curved sheet.
float lip(float ang, float key) {
    float scallop = 0.051*sin(ang*13.0+key*6.2831853)+0.031*cos(ang*25.0);
    return 1.72+scallop-0.27*exp(-ang*ang*36.0);
}
bool bladeAt(vec2 p, float key) {
    if (p.y<0.0 || p.y>1.81 || abs(p.x)>1.55) { return false; }
    if (abs(p.x)<0.027 && p.y<0.45) { return true; }
    if (key>=2.0) {
        float width = 0.35*sin(max(0.0,p.y-0.11)*1.86);
        return abs(p.x-0.13*sin(p.y*2.27))<width;
    }
    float curve = 1.71*(p.y-0.21)+0.17*sin((p.y-0.21)*4.51);
    if (abs(p.x)>curve || abs(p.x)>1.41-0.92*(p.y-0.87)*(p.y-0.87)) { return false; }
    float ang = atan(p.x,max(p.y,0.0001));
    float r = dot(p,p);
    if (r<1.66) { return true; }
    float edge = lip(ang,key);
    return r<=edge*edge;
}
float fan(vec3 orig, vec3 d, float key) {
    vec3 o = orig+vec3(0.0,1.0,0.0);
    float a = 0.19*d.x*d.x-0.17*d.y*d.y;
    float b = 0.38*d.x*o.x+(0.19-0.34*o.y)*d.y-d.z;
    float c = 0.19*o.x*o.x+o.y*(0.19-0.17*o.y)-o.z;
    float disc = b*b-4.0*a*c;
    if (disc<=0.0) { return 10000.0; }
    float q = -0.5*(b+mix(-1.0,1.0,step(0.0,b))*sqrt(disc));
    float t0 = q/max(1e-9,abs(a))*sign(a);
    float t1 = c/q;
    float best = 10000.0;
    if (abs(a)>1e-9 && abs(t0)<2.1 && bladeAt(o.xy+t0*d.xy,key)) { best=t0; }
    if (t1<best && abs(t1)<2.1 && bladeAt(o.xy+t1*d.xy,key)) { best=t1; }
    return best;
}
// Envelope of a ball whose radius varies continuously along the axis.
float capAt(vec3 o, vec3 d, float r) {
    float along = dot(o,d);
    vec3 perp = o-d*along;
    float disc = r*r-dot(perp,perp);
    if (disc<0.0) { return 1000.0; }
    return -along-sqrt(disc);
}
float timber(vec3 o, vec3 d, float ra, float rb, float h) {
    float k = (rb-ra)/(2.0*h);
    float r = 0.5*(ra+rb);
    float m = 1.0-k*k;
    float a = m-d.y*d.y;
    float b = m*dot(o.xz,d.xz)-(r+k*o.y)*k*d.y;
    float c = m*dot(o.xz,o.xz)-(r+k*o.y)*(r+k*o.y);
    float disc = b*b-a*c;
    if (disc>=0.0 && abs(a)>1e-8) {
        float t = (-b-sqrt(disc))/a;
        if (abs(o.y+t*d.y+k*r)<m*h) { return t; }
    }
    return min(capAt(o+vec3(0.0,h,0.0),d,ra),capAt(o-vec3(0.0,h,0.0),d,rb));
}
vec3 trace(vec3 eye, vec3 ray, float limit, int groups) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 inv = vec3(1.0)/(ray+vec3(1e-8));
    for (int g = 0; g < groups; g++) {
        vec4 lo = texelFetch(boundsTex,ivec2(0,g),0);
        vec4 hi = texelFetch(boundsTex,ivec2(1,g),0);
        vec3 t0g = (lo.xyz-eye)*inv;
        vec3 t1g = (hi.xyz-eye)*inv;
        vec3 entry = min(t0g,t1g);
        vec3 exitT = max(t0g,t1g);
        float start = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
        for (int i = int(lo.w); i < int(hi.w); i++) {
            vec4 center = texelFetch(poseTex,ivec2(0,i),0);
            vec4 v = texelFetch(poseTex,ivec2(2,i),0);
            vec3 off = eye-center.xyz;
            float proj = -dot(off,ray);
            vec3 rel = off+proj*ray;
            float r0 = 2.05*v.w;
            if (center.w<1.0) { r0=v.w+texelFetch(poseTex,ivec2(1,i),0).w; }
            if (dot(rel,rel)>r0*r0 || proj-r0>=best.x) { continue; }
            vec4 u = texelFetch(poseTex,ivec2(1,i),0);
            vec4 w = texelFetch(poseTex,ivec2(3,i),0);
            vec3 o = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
            vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
            float hit = proj;
            if (center.w>=1.0) {
                hit += u.w*fan(o/u.w,d,center.w);
            } else {
                hit += timber(o,d,u.w,w.w,v.w);
            }
            if (hit>0.0 && hit<best.x) { best=vec3(hit,float(i),0.0); }
        }
    }
    return best;
}
float canopy(vec2 p) {
    vec2 branch = vec2(p.x-0.7*p.y,0.47*p.y);
    float cloud = fbm(branch*1.13+vec2(0.07*sin(6.2831853*fract(time)),0.0));
    return smoothstep(0.44,0.59,cloud);
}
// Closest blocker in sunlight space. Use the same intersections as the camera.
vec4 draw(vec2 pixel) {
    vec3 axis = sun();
    vec3 lightOrigin = vec3((pixel-vec2(355.0,172.0))*0.069,0.0)+axis*(47.0/axis.z);
    vec3 hit = trace(lightOrigin,-axis,65.0/axis.z,60);
    float shade = canopy(lightOrigin.xy);
    vec3 clearing = vec3((pixel-vec2(256.0,133.0))*0.181,0.0)+axis*(47.0/axis.z);
    vec3 grove = trace(clearing,-axis,91.0/axis.z,136);
    float blocker = 47.0-grove.x*axis.z;
    if (grove.y<0.0) { blocker = -181.0; }
    return vec4(47.0-hit.x*axis.z,shade,blocker,canopy(clearing.xy));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
