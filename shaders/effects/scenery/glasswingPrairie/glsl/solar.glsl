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
uniform float gust;
uniform float furl;
uniform sampler2D poseTex;
uniform sampler2D sieveTex;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

float rigFov() {
    return viewTanHalfFov / 0.5773502691896258;
}

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 rigDirection(vec3 ray, vec3 right, vec3 up, vec3 ahead) {
    vec3 localRay = vec3(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    vec3 worldRay = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

bool moved;
float viewShift;
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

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

const float TAU = 6.28318530718;
float bell(float x) { return exp(-x*x); }
vec3 sun() { return normalize(vec3(0.136,0.135,1.0)); }
// Asymmetric costal margin and scalloped trailing edge. The same
// membrane and contour are used for the camera and solar visibility.
float wingSD(vec2 st, float seed) {
    float u = sat(0.5+0.5*st.y);
    float envelope = pow(sat(4.0*u*(1.0-u)),0.633)*(0.594+0.421*u);
    float scallop = 0.046*sin(u*23.0+TAU*seed)*smoothstep(0.24,0.85,u);
    float arch = mix(0.821+scallop,0.957+0.04*cos(seed*19.0),smoothstep(-0.23,0.18,st.x));
    float shift = 0.094*sin(TAU*0.5*u)-0.039*sin(TAU*u);
    return max(abs(st.x-shift)-envelope*arch,abs(st.y)-1.0);
}

vec3 membrane(vec3 eye, vec3 ray, vec3 center, vec4 across, vec4 axis, vec4 up, float seed) {
    float mid = dot(center-eye,ray);
    vec3 offset = eye-center+mid*ray;
    vec2 uv = vec2(dot(offset,across.xyz)/across.w,dot(offset,axis.xyz)/axis.w);
    vec2 dv = vec2(dot(ray,across.xyz)/across.w,dot(ray,axis.xyz)/axis.w);
    float camber = up.w;
    float curl = 0.32*camber;
    float a = camber*sq(dv.y)+curl*sq(dv.x);
    float b = dot(ray,up.xyz)+2.0*(camber*uv.y*dv.y+curl*uv.x*dv.x);
    float c = dot(offset,up.xyz)+camber*(sq(uv.y)-1.0)+curl*sq(uv.x);
    float det = b*b-4.0*a*c;
    if (det <= 0.0) { return vec3(180.0,0.0,0.0); }
    float q = -0.5*(b+(2.0*step(0.0,b)-1.0)*sqrt(det));
    float r0 = c/q;
    float r1 = q/max(0.0000000001,a);
    for (int j = 0; j < 2; j++) {
        float k = min(r0,r1);
        if (j > 0) { k = max(r0,r1); }
        vec2 st = uv+k*dv;
        if (mid+k > 0.0 && abs(st.x) <= 1.0 && abs(st.y) < 1.0 && wingSD(st,seed) <= 0.0) {
            return vec3(mid+k,st);
        }
    }
    return vec3(180.0,0.0,0.0);
}
// The closest approach to each section gives the radius and normal
// of a tapering stalk. Overlapping spherical ends keep the joints closed.
vec3 stalk(vec3 eye, vec3 ray, vec3 foot, vec4 bow, vec4 tip) {
    vec3 best = vec3(180.0);
    vec3 last = foot;
    for (int j = 1; j <= 6; j++) {
        float v = float(j)/6.0;
        vec3 end = mix(mix(foot,bow.xyz,v),mix(bow.xyz,tip.xyz,v),v);
        vec3 d = end-last;
        vec3 p = last-eye;
        vec3 a = p-ray*dot(p,ray);
        vec3 b = d-ray*dot(ray,d);
        float t = sat(-dot(a,b)/max(0.000000001,dot(b,b)));
        float u = v-(1.0-t)/6.0;
        float radius = mix(bow.w,tip.w,u);
        vec3 o = a+t*b;
        float f = sq(radius)-dot(o,o);
        if (f >= 0.0) {
            float dist = dot(p+d*t,ray)-sqrt(f);
            if (dist > 0.0 && dist < best.x) { best = vec3(dist,u,sqrt(f)/radius); }
        }
        last = end;
    }
    return best;
}

float bud(vec3 eye, vec3 ray, vec3 origin, vec4 u, vec4 v, vec4 w) {
    vec3 rel = eye-origin;
    vec3 size = vec3(u.w,v.w,w.w);
    vec3 a = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel))/size;
    vec3 b = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray))/size;
    float scale = 1.0/dot(b,b);
    float mid = -dot(a,b)*scale;
    vec3 foot = a+b*mid;
    float r2 = 1.0-dot(foot,foot);
    if (r2 <= 0.0) { return 180.0; }
    return mid-sqrt(r2*scale);
}
// Keep the opaque surface and both front membranes separately.

vec4 trace(vec3 eye, vec3 ray, float limit, vec2 bin, int layer) {
    vec3 best = vec3(limit);
    vec3 ids = vec3(0.0);
    ivec2 cell = clamp(ivec2(bin*512.0),ivec2(0),ivec2(511));
    int groups = 3;
    if (viewShift>0.0) { groups = 12; }
    for (int groupId = 0; groupId < groups; groupId++) {
        int sector = groupId/3;
        int y = layer*6+groupId%3+sector*12;
        vec4 wide = texelFetch(sieveTex,ivec2(cell.x,y),0);
        vec4 high = texelFetch(sieveTex,ivec2(cell.y,y+3),0);
        for (int ch = 0; ch < 4; ch++) {
            uint bits = uint(wide[ch]) & uint(high[ch]);
            for (int k = 0; k < 24; k++) {
                if (bits == 0u) { break; }
                uint next = bits & (bits-1u);
                int index = int(floatBitsToUint(float(next ^ bits)) >> 23u)-127;
                int i = sector*252+groupId%3*96+ch*24+index;
                bits = next;
                vec4 p = texelFetch(poseTex,ivec2(0,i),0);
                vec4 u = texelFetch(poseTex,ivec2(1,i),0);
                vec4 v = texelFetch(poseTex,ivec2(2,i),0);
                vec4 w = texelFetch(poseTex,ivec2(3,i),0);
                float key = float(i+1);
                if (p.w < 1.0) {
                    float d = membrane(eye,ray,p.xyz,u,v,w,p.w).x;
                    if (d >= best.x || d >= best.z) { continue; }
                    if (d < best.y) {
                        best.z = best.y;
                        ids.z = ids.y;
                        best.y = d;
                        ids.y = key;
                    } else {
                        best.z = d;
                        ids.z = key;
                    }
                } else {
                    float d = 180.0;
                    if (p.w > 1.9) { d = stalk(eye,ray,p.xyz,u,v).x; }
                    else { d = bud(eye,ray,p.xyz,u,v,w); }
                    if (d > 0.0 && d < best.x) {
                        best.x = d;
                        ids.x = key;
                    }
                }
            }
        }
    }
    return vec4(best,0.0);
}
vec4 draw(vec2 pixel) {
    moved = rigChanged();
    viewShift = leaving();
    vec3 start = vec3((pixel-vec2(256.0,139.0))*0.03125,0.0)+sun()*(19.0/sun().z);
    vec4 hit = trace(start,-sun(),38.0,pixel/vec2(512.0,256.0),1);
    return vec4(vec3(19.0)-hit.xyz*sun().z,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
