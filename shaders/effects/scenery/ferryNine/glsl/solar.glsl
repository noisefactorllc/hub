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
uniform float traffic;
uniform float wave;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
out vec4 fragColor;

vec3 sun() { return normalize(vec3(0.945,0.145,1.0)); }

vec3 trace(vec3 eye, vec3 ray, float limit) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 inv = vec3(1.0)/(ray+vec3(1e-8));
    for (int g = 0; g < 35; g++) {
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
            vec3 invLocal = vec3(1.0)/(d+vec3(1e-8));
            vec3 m = -o*invLocal;
            vec3 r = abs(invLocal)*extent;
            vec3 a = m-r;
            vec3 b = m+r;
            float nearT = max(a.x,max(a.y,a.z));
            float farT = min(b.x,min(b.y,b.z));
            if (nearT > 0.0 && nearT < min(farT,best.x)) {
                if (g >= 26 && g < 32) {
                    int part = (i-312)%24;
                    if (part <= 7) {
                        // Clip the four corners of the hull and passenger decks.
                        // The same planes cut primary, reflected and solar rays.
                        float run = 0.22;
                        float rake = 0.56;
                        if (part < 2) { run = 1.22; rake = 0.69; }
                        for (int j = 0; j < 4; j++) {
                            vec2 signs = vec2(1.0-2.0*float(j%2),1.0-2.0*float(j/2));
                            vec2 wall = signs*vec2(rake,1.0);
                            float depth = dot(wall,d.xz);
                            float gap = dot(vec2(rake,1.0),extent.xz)-rake*run-dot(wall,o.xz);
                            if (depth < 0.0) { nearT = max(nearT,gap/min(-0.00000001,depth)); }
                            else { farT = min(farT,gap/max(0.00000001,depth)); }
                        }
                        if (nearT >= min(farT,best.x)) { continue; }
                    }
                }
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
    vec3 hit = trace(start,-axis,150.0);
    return vec4(142.0-hit.x,hit.z,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
