#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float orbit;
uniform float track;
uniform float altitude;
uniform float starlight;
uniform float lamps;
uniform float brass;
uniform float polish;
uniform float motes;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
uniform sampler2D binsTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;

float sq(float a) { return a*a; }

float meridian() { return 1.023-0.493*(track-0.5); }
vec3 radial(float az) { return vec3(sin(az),0.0,cos(az)); }

vec3 moonAxis() { return normalize(0.95*radial(meridian())+vec3(0.0,1.0,0.0)); }

// Both the wall lining and the furniture use the same wrapped bay index.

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

// A finite circular groove leaves its inner rim visible through the bore.
float surface(vec3 o, vec3 d, vec3 size, int kind, float start, float limit) {
    vec2 cut = clipSlabs(o,d,size,vec2(-100.0,100.0));
    if (cut.x>=min(cut.y,limit) || cut.y<=start) { return limit; }
    if (kind==5) {
        vec3 q = vec3((o.x+o.z)*0.707106781,o.y,(o.x-o.z)*0.707106781);
        vec3 v = vec3((d.x+d.z)*0.707106781,d.y,(d.x-d.z)*0.707106781);
        cut = clipSlabs(q,v,size,cut);
    } else if (kind==4) {
        float m = -dot(o,d);
        vec3 delta = o+m*d;
        float disc = sq(size.x)-dot(delta,delta);
        if (disc<0.0) { return limit; }
        cut = vec2(m-sqrt(disc),m+sqrt(disc));
    } else if (kind>=2) {
        float a = max(0.00000001,dot(d.xz,d.xz));
        float m = -dot(o.xz,d.xz)/a;
        vec2 delta = o.xz+m*d.xz;
        float b = dot(delta,delta);
        float disc = sq(size.x)-b;
        if (disc<0.0) { return limit; }
        float span = sqrt(disc/a);
        cut = vec2(max(m-span,cut.x),min(m+span,cut.y));
        if (kind==3) {
            float gap = sq(size.x*0.906)-b;
            if (gap>0.0) {
                float inner = sqrt(gap/a);
                if (cut.x>=m-inner && cut.x<m+inner) { cut.x = m+inner; }
            }
        }
    }
    if (cut.x>start && cut.x<cut.y) { return min(cut.x,limit); }
    return limit;
}
vec2 closest(vec3 eye, vec3 ray, vec2 uv, int row, float start, float limit) {
    vec2 best = vec2(limit,-1.0);
    ivec2 cell = clamp(ivec2(uv*vec2(80.0,48.0)),ivec2(0),ivec2(79,47));
    for (int g = 0; g<8; g++) {
        vec4 bits = texelFetch(binsTex,cell+ivec2(80*g,row),0);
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
                // The round sleeves of each newel overlap. Intersect their shared
                // cylinder in one basis so equal depths keep the same material.
                if ((i>=216 && i<240) || (i>=360 && i<384)) {
                    o = rel;
                    d = ray;
                }
                float t = surface(o,d,vec3(u.w,v.w,w.w),int(center.w)/10,start,best.x);
                if (t<best.x) { best = vec2(t,float(i)); }
            }
        }
    }
    return best;
}
// The slit casts a narrow shaft onto the mounting and the stone.
vec4 draw(vec2 uv) {
    vec3 axis = moonAxis();
    vec2 foot = (uv-vec2(0.5))*20.0;
    vec3 eye = vec3(foot.x,0.0,foot.y)+axis*(9.0/axis.y);
    vec2 hit = closest(eye,-axis,uv,96,0.0,16.0);
    return vec4(9.0-axis.y*hit.x,0.0,0.0,1.0);
}

void main() { fragColor = draw(v_texCoord); }
