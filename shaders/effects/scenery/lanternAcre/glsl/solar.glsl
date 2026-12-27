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
uniform float draft;
uniform float flame;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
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
float ridge(float d, float w) { return exp(-sq(d/w)); }
float flank(float x) { return mix(-1.0,1.0,step(0.0,x)); }
vec3 safeUnit(vec3 p) { return p*inversesqrt(max(1.0e-12,dot(p,p))); }

// Open at the base. Join two ellipsoidal shells of different height
// along their common equator. Both roots matter through the aperture.
float envelope(vec3 p, vec3 v, float limit) {
    float nearT = limit;
    for (int j = 0; j < 2; j++) {
        float scale = 0.59;
        if (j==1) { scale = 1.66666667; }
        vec3 a = vec3(p.x,(p.y-0.4)*scale,p.z);
        vec3 d = vec3(v.x,v.y*scale,v.z);
        float k = 1.0/dot(d,d);
        float m = -dot(a,d)*k;
        vec3 foot = a+m*d;
        float h = (1.0-dot(foot,foot))*k;
        if (h<=0.0) { continue; }
        float halfT = sqrt(h);
        float first = m-halfT;
        float last = m+halfT;
        float y0 = p.y+v.y*first;
        float y1 = p.y+v.y*last;
        if (first>0.0 && y0>=-1.0 && ((j==0 && y0<=0.4) || (j==1 && y0>=0.4))) { nearT = min(first,nearT); }
        if (last>0.0 && y1>=-1.0 && ((j==0 && y1<=0.4) || (j==1 && y1>=0.4))) { nearT = min(last,nearT); }
    }
    return nearT;
}

vec3 trace(vec3 eye, vec3 ray, float limit) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 inv = vec3(flank(ray.x),flank(ray.y),flank(ray.z))/max(abs(ray),vec3(0.0000001));
    float rayInv = 1.0/dot(ray,ray);
    for (int g = 0; g < 25; g++) {
        vec4 lo = texelFetch(boundsTex,ivec2(0,g),0);
        vec4 hi = texelFetch(boundsTex,ivec2(1,g),0);
        vec3 t0g = (lo.xyz-eye)*inv;
        vec3 t1g = (hi.xyz-eye)*inv;
        vec3 entry = min(t0g,t1g);
        vec3 exitT = max(t0g,t1g);
        float start = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
        for (int i = int(lo.w); i < int(hi.w); i++) {
            vec3 rel = eye-texelFetch(poseTex,ivec2(0,i),0).xyz;
            vec4 u = texelFetch(poseTex,ivec2(1,i),0);
            vec3 foot = rel-dot(ray,rel)*rayInv*ray;
            if (dot(foot,foot)>sq(u.w*1.411)) { continue; }
            vec4 v = texelFetch(poseTex,ivec2(2,i),0);
            vec4 w = texelFetch(poseTex,ivec2(3,i),0);
            vec3 size = vec3(u.w,v.w,w.w);
            vec3 a = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel))/size;
            vec3 b = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray))/size;
            float hit = envelope(a,b,best.x);
            if (hit<best.x) { best = vec3(hit,float(i),0.0); }
            if (abs(b.y)>0.00001) {
                float span = (-1.0-a.y)/b.y;
                float r = length(a.xz+span*b.xz);
                if (span>0.0 && span<best.x && r<0.574 && r>0.528) {
                    best = vec3(span,float(i),1.0);
                }
            }
            vec3 p = (a+vec3(0.0,0.867,0.0))*vec3(11.91,4.37,11.91);
            vec3 d = b*vec3(11.91,4.37,11.91);
            float invD = 1.0/dot(d,d);
            float z = -dot(p,d)*invD;
            vec3 q = p+z*d;
            float h = 1.0-dot(q,q);
            if (h>0.0) {
                float flameT = z-sqrt(h*invD);
                if (flameT>0.0 && flameT<best.x) { best = vec3(flameT,float(i),2.0); }
            }
        }
    }
    return best;
}
vec3 sun() { return normalize(vec3(-0.14,0.07,1.0)); }

// Parallel solar rays through an orthographic slice shared by surfaces and mist.
vec4 draw(vec2 pixel) {
    vec3 axis = sun()/sun().z;
    vec3 start = vec3((pixel-vec2(256.0,128.0))*0.077,0.0)+axis*142.0;
    vec3 hit = trace(start,-axis,150.0);
    return vec4(142.0-hit.x,hit.z,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
