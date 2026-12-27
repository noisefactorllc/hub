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
uniform float energy;
uniform float transit;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
uniform sampler2D binsTex;
out vec4 fragColor;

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

vec3 trace(vec3 eye, vec3 ray, int row, float start, float limit, ivec2 sunCell) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 dir = ray;
    vec2 slope = dir.xy/max(vec2(0.000001),abs(dir.xy)+vec2(max(dir.z,0.0)));
    ivec2 cell = clamp(ivec2((slope+vec2(1.0))*vec2(48.0,32.0)),ivec2(0),ivec2(95,63));
    if (row == 128) { cell = sunCell; }
    for (int g = 0; g<9; g++) {
        vec4 bits = texelFetch(binsTex,cell+ivec2(96*g,row),0);
        if (dir.z<=0.0 && row<128) { bits = vec4(16777215.0); }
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
                vec2 slab = clipSlabs(o,d,vec3(u.w,v.w,w.w),vec2(-1000.0,1000.0));
                if (center.w==18.0) {
                    // Plate and hot-driven rivets share the same local frame.
                    slab = clipSlabs(o,d,vec3(u.w,v.w,0.414),vec2(-1000.0,1000.0));
                    if (d.z>0.00001) {
                        float atPlate = (-0.411-o.z)/d.z;
                        vec2 face = o.xy+d.xy*atPlate;
                        float base = floor(face.y/0.237+0.5)*0.237;
                        float col = 2.0*step(0.0,face.x)-1.0;
                        for (int j0 = 0; j0<2; j0++) {
                            float x = col*(0.392-float(j0)*0.113);
                            vec3 delta = o-vec3(x,base,-0.411);
                            float mid = -dot(delta,d)/dot(d,d);
                            vec3 radial = delta+d*mid;
                            float gap = 0.001936-dot(radial,radial);
                            if (gap<0.0 || abs(base)>3.13) { continue; }
                            float dt = sqrt(gap/dot(d,d));
                            if (mid-dt>start && mid-dt<slab.x) { slab = vec2(mid-dt,mid+dt); }
                        }
                    }
                }
                if (center.w==16.0) {
                    float aa = dot(d.xz,d.xz);
                    float mid = -dot(o.xz,d.xz)/max(0.0000001,aa);
                    vec2 radial = o.xz+mid*d.xz;
                    float gap = u.w*u.w-dot(radial,radial);
                    if (gap<=0.0) { continue; }
                    float dt = sqrt(gap/max(0.0000001,aa));
                    slab = vec2(max(mid-dt,slab.x),min(mid+dt,slab.y));
                }
                if (center.w==15.0 && slab.x<slab.y && slab.x<best.x) {
                    // Cut away the deep channels on both sides of the web.
                    vec2 web = clipSlabs(o,d,vec3(u.w*0.29,v.w,w.w),vec2(-1000.0,1000.0));
                    vec2 flange = clipSlabs(o-vec3(0.0,0.0,w.w*0.879),d,vec3(u.w,v.w,w.w*0.121),vec2(-1000.0,1000.0));
                    vec2 rear = clipSlabs(o+vec3(0.0,0.0,w.w*0.879),d,vec3(u.w,v.w,w.w*0.121),vec2(-1000.0,1000.0));
                    slab = vec2(1000.0);
                    if (web.x>start && web.x<web.y) { slab = web; }
                    if (flange.x>start && flange.x<min(flange.y,slab.x)) { slab = flange; }
                    if (rear.x>start && rear.x<min(rear.y,slab.x)) { slab = rear; }
                }
                if (slab.x>start && slab.x<min(slab.y,best.x)) {
                    best = vec3(slab.x,float(i),slab.y-slab.x);
                }
            }
        }
    }
    return best;
}
vec3 sun() { return normalize(vec3(-0.42,0.28,1.0)); }
// Parallel solar rays through an orthographic slice shared by surfaces and mist.
vec4 draw(vec2 pixel) {
    vec3 axis = sun()/sun().z;
    vec3 start = vec3((pixel-vec2(256.0,128.0))*0.077,0.0)+axis*142.0;
    vec3 hit = trace(start,-axis,128,0.0,150.0,ivec2(pixel/8.0));
    return vec4(142.0-hit.x,hit.z,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
