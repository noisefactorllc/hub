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
uniform float pitch;
uniform float heat;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
out vec4 fragColor;

float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

vec3 sun() { return normalize(vec3(0.56,0.085,1.0)); }

// Signed transverse coordinate along a swept vane, normalized by its chord.
float chord(vec2 p, float phase) {
    float r = length(p);
    vec2 v = p/max(0.0001,r);
    vec2 a = vec2(v.x*v.x-v.y*v.y,2.0*v.x*v.y);
    vec2 lobes = vec2(a.x*a.x-a.y*a.y,2.0*a.x*a.y);
    vec2 curve = turn(lobes,-4.0*(phase+0.52*r-0.12));
    float width = (0.15+0.079*pitch)*(0.19+sin(3.14159*r))*smoothstep(0.0,0.19,1.0-r);
    return (1.0-curve.x)*sq(r)/max(0.000001,sq(width));

}

vec3 trace(vec3 eye, vec3 ray, float limit) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 inv = vec3(1.0)/(ray+vec3(1e-8));
    for (int g = 0; g < 13; g++) {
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
            vec4 v = texelFetch(poseTex,ivec2(2,i),0);
            vec4 w = texelFetch(poseTex,ivec2(3,i),0);
            vec3 o = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
            vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
            vec3 extent = vec3(u.w,v.w,w.w);
            if (i == int(lo.w)) {
                vec3 z = o/extent.x;
                float bend = 0.08+0.14*pitch;
                float b0 = dot(z,d);
                float disc = sq(b0)-dot(z,z)+0.0058;
                if (disc >= 0.0) {
                    float tHub = (-b0-sqrt(disc))*extent.x;
                    if (tHub > 0.0 && tHub < best.x) { best = vec3(tHub,float(i),2.0); }
                }
                // z = bend * radius^2. Pick the root inside the axial slab.
                if (abs(d.z) < 0.0001) { continue; }
                float axisT = -z.z/d.z;
                vec2 sectionXY = z.xy+axisT*d.xy;
                float slope = 2.0*bend*dot(sectionXY,d.xy)-d.z;
                float c0 = bend*dot(sectionXY,sectionXY);
                float det = sq(slope)-4.0*bend*dot(d.xy,d.xy)*c0;
                if (det > 0.0) {
                    float dist = axisT-2.0*c0/(slope-sign(d.z)*sqrt(det)+1e-8);
                    vec2 xy = z.xy+dist*d.xy;
                    float tVane = dist*extent.x;
                    if (tVane > 0.0 && tVane < best.x && dot(xy,xy) < 1.0) {
                        float local = chord(xy,texelFetch(poseTex,ivec2(0,i),0).w);
                        if (local <= 1.0) { best = vec3(tVane,float(i),local); }
                    }
                }
                // The lattice fits in a much narrower box than the swept disc.
                // Skip testing individual braces for rays outside the mast.
                vec3 hub = texelFetch(poseTex,ivec2(0,i),0).xyz;
                vec3 foot = hub+vec3(0.09,0.0,0.38);
                vec3 pad = vec3(extent.x*0.362+0.13,0.37,extent.x*0.34+0.13);
                vec3 a0 = (vec3(foot.x,-0.64,foot.z)-pad-eye)*inv;
                vec3 b1 = (foot+pad-eye)*inv;
                vec3 beginAt = min(a0,b1);
                vec3 endAt = max(a0,b1);
                float tMin = max(0.0,max(beginAt.x,max(beginAt.y,beginAt.z)));
                if (tMin > min(best.x,min(endAt.x,min(endAt.y,endAt.z)))) { break; }
                continue;
            }
            vec3 invLocal = vec3(1.0)/(d+vec3(1e-8));
            vec3 m = -o*invLocal;
            vec3 r = abs(invLocal)*extent;
            vec3 a = m-r;
            vec3 b = m+r;
            float nearT = max(a.x,max(a.y,a.z));
            float farT = min(b.x,min(b.y,b.z));
            if (nearT > 0.0 && nearT < min(farT,best.x)) {
                best = vec3(nearT,float(i),farT-nearT);
            }
        }
    }
    return best;
}

// Parallel solar rays through an orthographic slice shared by surfaces and mist.
vec4 draw(vec2 pixel) {
    vec3 axis = sun()/sun().z;
    vec3 start = vec3((pixel-vec2(256.0,128.0))*0.077,0.0)+axis*142.0;
    vec3 hit = trace(start,-sun(),174.0);
    return vec4(142.0-hit.x*sun().z,hit.z,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
