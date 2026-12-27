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
uniform float incline;
uniform float lift;
uniform sampler2D poseTex;
uniform sampler2D binsTex;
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

float turnTime() { return fract(time)*6.28318530718; }
float bell(float a) { return exp(-a*a); }
float sideOf(float x) { return 2.0*step(0.0,x)-1.0; }
float reciprocal(float x) { return sideOf(x)/max(0.00000001,abs(x)); }
vec3 inverseRay(vec3 d) {
    return (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.00000001));
}
vec3 camera() {
    return vec3(2.717*(travel-0.5),2.719+0.93*(altitude-0.5),2.19*(approach-0.5));
}
vec3 sun() { return vec3(-0.213,1.0,0.171); }
vec2 projectSun(vec3 p) {
    return (p.xz-p.y*sun().xz-vec2(0.0,14.31))/12.0;
}
// The tilt frame carries the tooth roots, heated rims, suspension
// and discharge nozzles. Only the rim and teeth turn in this frame.
float wheelR(float k) { return 1.817+1.907*k; }
float wheelA(float k) {
    return (incline-0.51)*(0.173-0.049*k)*cos(2.91*k)+0.023*sin(turnTime()+k*2.1);
}
float spin(float k) {
    float t = turnTime();
    return t*(1.0-4.0*fract(0.5*k))+0.079*sin(3.0*t+k)+0.191*k;
}
float gauge(float k) { return 0.193+0.061*k; }
vec3 wheel(float k) {
    return vec3(0.0,5.371+1.373*k+0.719*(lift-0.5),14.31);
}
vec3 axial(float k) {
    float a = wheelA(k);
    return vec3(0.0,cos(a),sin(a));
}
vec3 radiusAxis(float k, float theta) {
    float a = wheelA(k);
    return vec3(cos(theta),-sin(theta)*sin(a),sin(theta)*cos(a));
}
// A shared set of masks projects exact oriented components into
// perspective tiles and the overhead transmission atlas.
vec3 trace(vec3 eye, vec3 ray, float limit, vec2 tileUV, int viewId) {
    vec3 best = vec3(limit,-1.0,0.0);
    ivec2 tile = clamp(ivec2((tileUV+vec2(1.0))*vec2(32.0,24.0)),ivec2(0),ivec2(63,47));
    for (int g = 0; g<14; g++) {
        vec4 words = texelFetch(binsTex,tile+ivec2(64*g,48*viewId),0);
        if (dot(words,vec4(1.0))==0.0) { continue; }
        for (int lane = 0; lane<4; lane++) {
            uint bits = uint(words[lane]);
            for (int j = 0; j<20; j++) {
                if (bits==0u) { break; }
                int i = 80*g+20*lane+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 origin = texelFetch(poseTex,ivec2(0,i),0);
                vec4 u = texelFetch(poseTex,ivec2(1,i),0);
                vec4 v = texelFetch(poseTex,ivec2(2,i),0);
                vec4 w = texelFetch(poseTex,ivec2(3,i),0);
                vec3 rel = eye-origin.xyz;
                vec3 o = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
                vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
                vec3 extent = vec3(u.w,v.w,w.w);
                vec3 inv = inverseRay(d);
                vec3 c0 = (-extent-o)*inv;
                vec3 c1 = (extent-o)*inv;
                vec3 lo = min(c0,c1);
                vec3 hi = max(c0,c1);
                float nearT = max(lo.x,max(lo.y,lo.z));
                float farT = min(hi.x,min(hi.y,hi.z));
                if (nearT>=min(best.x,farT) || farT<0.0) { continue; }
                if (origin.w>=20.0) {
                    float a = dot(d.xz,d.xz);
                    if (a>0.000000001) {
                        float middle = -dot(o.xz,d.xz)/a;
                        vec2 r = o.xz+d.xz*middle;
                        float h = sq(extent.x)-dot(r,r);
                        if (h<=0.0) { continue; }
                        float span = sqrt(h/a);
                        nearT = max(nearT,middle-span);
                        farT = min(farT,middle+span);
                    } else if (dot(o.xz,o.xz)>sq(extent.x)) { continue; }
                }
                if (nearT>0.0 && nearT<min(best.x,farT)) {
                    best = vec3(nearT,float(i),farT-nearT);
                }
            }
        }
    }
    return best;
}
// Intersect an annular cylinder, retaining both intervals across the bore.
float sleeve(vec3 o, vec3 d, float ring, float bore, float h) {
    vec2 slab = (vec2(-h,h)-vec2(o.y))*reciprocal(d.y);
    float lo = min(slab.x,slab.y);
    float hi = max(slab.x,slab.y);
    float a = dot(d.xz,d.xz);
    if (a<0.000000001) {
        float r = length(o.xz);
        if (r<ring && r>=bore && lo>0.0) { return lo; }
        return 131.0;
    }
    float mid = -dot(d.xz,o.xz)/a;
    vec2 c = o.xz+d.xz*mid;
    float dist = dot(c,c);
    float disc = ring*ring-dist;
    if (disc<=0.0) { return 131.0; }
    float delta = sqrt(disc/a);
    lo = max(lo,mid-delta);
    hi = min(hi,mid+delta);
    float inside = bore*bore-dist;
    if (inside>0.0) {
        float core = sqrt(inside/a);
        if (lo>=mid-core && lo<mid+core) { lo = mid+core; }
    }
    if (lo<hi && lo>0.0) { return lo; }
    return 131.0;
}
vec3 machine(vec3 eye, vec3 ray, vec3 raw) {
    vec3 hit = raw;
    for (int i = 0; i<3; i++) {
        float k = float(i);
        vec3 rel = eye-wheel(k);
        float a = -wheelA(k);
        vec3 o = vec3(rel.x,turn(rel.yz,a));
        vec3 d = vec3(ray.x,turn(ray.yz,a));
        float r = wheelR(k);
        float distanceT = sleeve(o,d,r+0.017,r-0.311-0.081*k,gauge(k));
        if (distanceT<hit.x) { hit = vec3(distanceT,1120.0+k,0.0); }
    }
    vec3 local = eye-vec3(0.0,1.011,14.31);
    float apron = sleeve(local,ray,3.931,3.679,1.107);
    if (apron<hit.x) { hit = vec3(apron,1123.0,0.0); }
    float lip = sleeve(local-vec3(0.0,0.991,0.0),ray,4.047,3.661,0.11);
    if (lip<hit.x) { hit = vec3(lip,1124.0,0.0); }
    float steel = sleeve(local-vec3(0.0,1.059,0.0),ray,3.701,0.0,0.037);
    if (steel<hit.x) { hit = vec3(steel,1125.0,0.0); }
    return hit;
}
vec4 draw(vec2 pixel) {
    vec2 coord = pixel/vec2(192.0)-vec2(1.0);
    vec3 base = vec3(coord.x*12.0,0.0,14.31+coord.y*12.0);
    vec3 eye = base+sun()*19.0;
    vec3 ray = -sun();
    vec3 hit = trace(eye,ray,22.0,coord,1);
    hit = machine(eye,ray,hit);
    return vec4(19.0-hit.x,hit.z,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
