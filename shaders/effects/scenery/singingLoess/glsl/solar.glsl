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
uniform float suspension;
uniform float striation;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
out vec4 fragColor;

vec3 sun() { return normalize(vec3(0.197,1.0,-0.137)); }
vec3 reciprocal(vec3 d) {
    return (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.000001));
}
vec2 clipSlabs(vec3 o, vec3 d, vec3 ext, vec2 span) {
    vec3 inv = reciprocal(d);
    vec3 a = (-ext-o)*inv;
    vec3 b = (ext-o)*inv;
    vec3 enter = min(a,b);
    vec3 leave = max(a,b);
    return vec2(max(max(enter.x,enter.y),max(enter.z,span.x)),min(min(leave.x,leave.y),min(leave.z,span.y)));
}

vec2 cutCrystal(vec3 o, vec3 d, vec3 ext) {
    vec2 span = clipSlabs(o,d,ext,vec2(-4096.0,4096.0));
    if (span.y<=max(span.x,0.0)) { return span; }
    vec3 face = vec3(0.74*o.x+o.z,0.74*o.x-o.z,o.y+o.x*0.042+o.z*0.028);
    vec3 rate = vec3(0.74*d.x+d.z,0.74*d.x-d.z,d.y+d.x*0.042+d.z*0.028);
    vec3 halfSize = vec3(vec2(0.55*ext.x+0.74*ext.z),ext.y-0.12*ext.y);
    return clipSlabs(face,rate,halfSize,span);
}

vec3 trace(vec3 eye, vec3 ray, float limit) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 inv = reciprocal(ray);
    for (int g = 0; g < 7; g++) {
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
            if (u.w<0.00001) { continue; }
            vec4 v = texelFetch(poseTex,ivec2(2,i),0);
            vec4 w = texelFetch(poseTex,ivec2(3,i),0);
            vec3 o = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
            vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
            vec3 extent = vec3(u.w,v.w,w.w);
            vec2 span = cutCrystal(o,d,extent);
            float nearT = span.x;
            float farT = span.y;
            if (nearT > 0.0 && nearT < min(farT,best.x)) {
                best = vec3(nearT,float(i),farT-nearT);
            }
        }
    }
    return best;
}
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(256.0,32.0))*0.037;
    vec3 axis = sun()/sun().y;
    vec3 start = vec3(p.x,0.0,p.y)+axis*9.7;
    vec3 hit = trace(start,-axis,11.0);
    return vec4(9.7-hit.x,hit.z,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
