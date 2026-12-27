#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float fan;
uniform float sunrise;
uniform float luster;
uniform float chop;
uniform float salinity;
uniform float motes;
uniform float focus;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
uniform sampler2D binsTex;
out vec4 fragColor;

vec3 sun() { return normalize(vec3(0.234,0.042+0.137*sunrise,1.0)); }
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
    vec3 face = vec3(0.74*o.x+o.z,0.74*o.x-o.z,o.y+o.x*0.64+o.z*0.46);
    vec3 rate = vec3(0.74*d.x+d.z,0.74*d.x-d.z,d.y+d.x*0.64+d.z*0.46);
    vec3 halfSize = vec3(vec2(0.55*ext.x+0.74*ext.z),ext.y-0.31*ext.x);
    return clipSlabs(face,rate,halfSize,span);
}
vec3 traceSun(vec3 eye, vec3 ray, float limit, ivec2 cell, int firstGroup, int endGroup) {
    vec3 best = vec3(limit,-1.0,0.0);
    float start = 0.0;
    int row = 128;
    for (int g = firstGroup; g<endGroup; g++) {
        vec4 bits = texelFetch(binsTex,cell+ivec2(96*g,row),0);
        if (dot(bits,vec4(1.0))<0.5) { continue; }
        for (int lane = 0; lane<4; lane++) {
            uint mask = uint(bits[lane]);
            for (int j = 0; j<24; j++) {
                if (mask==0u) { break; }
                uint first = mask & (~mask+1u);
                mask = mask & (mask-1u);
                int i = 96*g+24*lane+int(floatBitsToUint(float(first))>>23u)-127;
                vec4 center = texelFetch(boundsTex,ivec2(0,i),0);
                vec3 rel = eye-center.xyz;
                vec3 box = texelFetch(boundsTex,ivec2(1,i),0).xyz;
                vec2 test = clipSlabs(rel,ray,box,vec2(start,best.x));
                if (test.y<=test.x) { continue; }
                vec4 u = texelFetch(poseTex,ivec2(1,i),0);
                vec4 v = texelFetch(poseTex,ivec2(2,i),0);
                vec4 w = texelFetch(poseTex,ivec2(3,i),0);
                vec3 o = vec3(dot(rel,u.xyz),dot(rel,v.xyz),dot(rel,w.xyz));
                vec3 d = vec3(dot(ray,u.xyz),dot(ray,v.xyz),dot(ray,w.xyz));
                vec2 slab = cutCrystal(o,d,vec3(u.w,v.w,w.w));
                if (slab.x>start && slab.x<min(slab.y,best.x)) {
                    best = vec3(slab.x,float(i),slab.y-slab.x);
                }
            }
        }
    }
    return best;
}

// Parallel rays captured in the sun frame.
vec4 draw(vec2 pixel) {
    vec3 axis = sun()/sun().z;
    vec3 start = vec3((pixel-vec2(256.0,128.0))*0.077,0.0)+axis*142.0;
    ivec2 cell = ivec2(pixel/8.0);
    vec3 hit = traceSun(start,-axis,150.0,cell,0,4);
    // Preserve the two original channels, including the old miss depth.
    // The extended frame uses a sentinel behind the furthest rear fan.
    float limit = 462.0;
    if (hit.y>=0.0) { limit = hit.x; }
    vec3 extra = traceSun(start,-axis,limit,cell,4,8);
    vec3 origin = vec3((pixel-vec2(256.0,128.0))*0.308,0.0)+axis*142.0;
    ivec2 tile = ivec2(pixel/vec2(16.0,8.0))+ivec2(64,0);
    vec3 outer = traceSun(origin,-axis,462.0,tile,0,8);
    return vec4(142.0-hit.x,hit.z,142.0-extra.x,142.0-outer.x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
