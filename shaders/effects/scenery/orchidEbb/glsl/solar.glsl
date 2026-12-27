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
uniform float aperture;
uniform float sway;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
uniform sampler2D binsTex;
out vec4 fragColor;

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }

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

// Break the rounded cobbles along three joint planes.
vec3 facets(vec3 q) {
    return vec3(q.x+0.77*q.y+0.131*q.z,q.y-0.739*q.z-0.413*q.x,q.z-0.557*q.x+0.73*q.y);
}
vec3 widths(float key) {
    float shift = 0.151*fract(key);
    return vec3(0.837+shift,0.923-0.619*shift,1.016-shift);
}
// The lip can curl back over the mouth. Test both crossings of the flared sheet.
float ruffledOrchidPetalCutout(vec2 st, float seed) {
    float u = sat((st.y+1.0)*0.5);
    float flare = 0.067+0.431*sq(u)+0.339*u;
    float ruffle = (0.043*sin(u*8.0+seed*11.3)+0.031*cos(u*15.0-seed*7.1))*smoothstep(0.28,0.92,u);
    float tip = 0.069*sin(st.x*13.0+seed*6.2831853)+0.033*sin(st.x*21.3+seed*3.71);
    float border = 0.897+tip-0.119*sq(st.x)-st.y;
    return min(flare+ruffle-abs(st.x),min(border,st.y+1.0));
}

float flutedSheet(vec3 o, vec3 d, float seed, vec2 span) {
    vec3 p = o+span.x*d;
    float a = 0.413*sq(d.y)+0.201*sq(d.x);
    float b = 0.413*(p.y+1.0)*d.y+0.201*p.x*d.x-0.5*d.z;
    float c = 0.413*sq(p.y+1.0)+0.201*sq(p.x)-0.841-p.z;
    float disc = b*b-a*c;
    if (disc<=0.0) { return 1000.0; }
    float safe = -b-(step(0.0,b)*2.0-1.0)*sqrt(disc);
    float nearest = 1000.0;
    for (int passId = 0; passId<2; passId++) {
        float dist = c/safe;
        if (passId==1) {
            if (abs(a)<0.0000001) { continue; }
            dist = safe/a;
        }
        float hit = span.x+dist;
        if (hit<span.x-0.00001 || hit>=min(nearest,span.y+0.00001)) { continue; }
        vec2 uv = p.xy+d.xy*dist;
        if (ruffledOrchidPetalCutout(uv,seed)>0.0) { nearest = hit; }
    }
    return nearest;
}
// Recover the local parabola from the endpoints and midpoint. Each chord
// is clipped to a narrow axial slab before solving its circular cross section.
float fiber(vec3 o, vec3 d, vec4 arc, vec2 span, float key) {
    float nearest = 1000.0;
    for (int k = 0; k<4; k++) {
        float y = -1.0+0.5*float(k);
        vec2 offset = arc.xy*(1.0-y*y);
        vec2 slope = -arc.xy*(2.0*y+0.5)/arc.z;
        vec2 p = o.xz-offset-(o.y-y*arc.z)*slope;
        vec2 v = d.xz-d.y*slope;
        // Solve a conic frustum over each chord, with identical radii at the joins.
        float flare = 0.0;
        if (key>2.5 && key<3.0) { flare = 0.359*arc.w; }
        float slopeR = flare*(0.625+0.5*y)/arc.z;
        float startR = arc.w+flare*sq(0.5*y+0.5);
        float R = startR+(o.y-y*arc.z)*slopeR;
        float dr = d.y*slopeR;
        float aa = dot(v,v)-dr*dr;
        float inv = (step(0.0,d.y)*2.0-1.0)/max(0.0000001,abs(d.y));
        float head = (y*arc.z-o.y-0.003*arc.w)*inv;
        float tail = ((y+0.5)*arc.z-o.y+0.003*arc.w)*inv;
        float lo = max(span.x,min(head,tail));
        float hi = min(span.y,max(head,tail));
        if (lo>=hi) { continue; }
        vec2 base = p+v*lo;
        float rad = R+dr*lo;
        float c = dot(base,base)-rad*rad;
        if (c<=0.0) { nearest = min(nearest,lo); continue; }
        float b = dot(base,v)-rad*dr;
        float disc = b*b-aa*c;
        if (disc<=0.0) { continue; }
        float denom = sqrt(disc)-b;
        if (denom>0.0 && c<(hi-lo)*denom) { nearest = min(nearest,lo+c/denom); }
    }
    return nearest;
}

// A wrack frond drapes back down toward the pool on either side of its arch.
float wrack(vec3 p, vec3 d, vec2 span, float seed) {
    vec3 q = p+d*span.x;
    float b = q.y*d.y+0.5*d.z;
    float c = q.y*q.y+q.z-0.841;
    float a = d.y*d.y;
    float disc = b*b-a*c;
    if (disc<=0.0) { return 1000.0; }
    float safe = -b-(step(0.0,b)*2.0-1.0)*sqrt(disc);
    float nearest = 1000.0;
    for (int k = 0; k<2; k++) {
        float dt = c/safe;
        if (k==1) {
            if (a<0.0000001) { continue; }
            dt = safe/a;
        }
        float t = dt+span.x;
        if (t<span.x || t>=min(nearest,span.y)) { continue; }
        vec2 st = q.xy+dt*d.xy;
        float mid = 0.271*sin(st.y*5.33+seed*12.0);
        float width = (0.601+0.123*sin(st.y*17.3+seed*0.737))*sqrt(max(0.0,1.0-st.y*st.y));
        if (abs(st.x-mid)<width) { nearest = t; }
    }
    return nearest;
}
vec4 trace(vec3 eye, vec3 ray, int row, float start, float limit, ivec2 sunCell) {
    vec4 best = vec4(limit,-1.0,limit,-1.0);
    vec3 dir = ray;
    vec2 slope = dir.xy/max(vec2(0.000001),abs(dir.xy)+vec2(max(dir.z,0.0)));
    ivec2 cell = clamp(ivec2((slope+vec2(1.0))*vec2(48.0,32.0)),ivec2(0),ivec2(95,63));
    if (row == 128) { cell = sunCell; }
    for (int g = 0; g<8; g++) {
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
                vec2 test = clipSlabs(rel,ray,box,vec2(start,best.z));
                if (test.y<=test.x) { continue; }
                vec4 u = texelFetch(poseTex,ivec2(1,i),0);
                vec4 v = texelFetch(poseTex,ivec2(2,i),0);
                vec4 w = texelFetch(poseTex,ivec2(3,i),0);
                vec3 o = vec3(dot(rel,u.xyz),dot(rel,v.xyz),dot(rel,w.xyz));
                vec3 d = vec3(dot(ray,u.xyz),dot(ray,v.xyz),dot(ray,w.xyz));
                vec3 extent = vec3(u.w,v.w,w.w);
                vec2 slab = clipSlabs(o,d,extent,vec2(start,best.z));
                if (slab.x>=slab.y) { continue; }
                vec3 p = o/extent;
                vec3 delta = d/extent;
                float t = slab.x;
                if (center.w<1.0) {
                    t = flutedSheet(p,delta,center.w,slab);
                } else if (center.w>=2.0 && center.w<4.0) {
                    vec4 arc = texelFetch(poseTex,ivec2(4,i),0);
                    t = fiber(o,d,arc,slab,center.w);
                } else if ((center.w>=5.0 && center.w<6.0) || center.w>=7.0) {
                    t = wrack(p,delta,slab,center.w);
                } else {
                    if (center.w>=6.0 && center.w<7.0) {
                        slab = clipSlabs(facets(p),facets(delta),widths(center.w),slab);
                        if (slab.x>=slab.y) { continue; }
                        t = slab.x;
                    }
                    float aa = max(dot(delta,delta),0.0000001);
                    float mid = -dot(p,delta)/aa;
                    vec3 radial = p+mid*delta;
                    float gap = 1.0-dot(radial,radial);
                    if (gap<=0.0) { continue; }
                    float dt = sqrt(gap/aa);
                    t = max(t,mid-dt);
                    if (t>=min(mid+dt,slab.y)) { continue; }
                }
                if (t<=start || t>=best.z) { continue; }
                if (t<best.x) {
                    best = vec4(t,float(i),best.x,best.y);
                    if (center.w>=1.0 || row!=0) { best.z = best.x; best.w = -1.0; }
                } else {
                    best.z = t;
                    best.w = float(i);
                }
            }
        }
    }
    return best;
}
vec3 sun() { return normalize(vec3(0.611,0.231,1.0)); }
// Parallel solar rays through an orthographic slice shared by surfaces and mist.
vec4 draw(vec2 pixel) {
    vec3 axis = sun()/sun().z;
    vec3 start = vec3((pixel-vec2(256.0,128.0))*0.077,0.0)+axis*142.0;
    vec4 hit = trace(start,-axis,128,0.0,150.0,ivec2(pixel/8.0));
    return vec4(142.0-hit.x,hit.y,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
