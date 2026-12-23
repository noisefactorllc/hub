#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float lavender;
uniform float sunlight;
uniform float breeze;
uniform float haze;
uniform float warmth;
uniform sampler2D crestTex;
uniform sampler2D patchTex;
in vec2 v_texCoord;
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

float wave() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float cp(float q) { return 6.28318530718*fract(q/24.0); }
float tile(vec2 p, vec2 count) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    vec2 a = l-count*floor(l/count);
    vec2 b = a+vec2(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}

float ribbon(float z) {
    float a = cp(z);
    return 1.301*sin(a-0.719)+0.173*sin(2.0*a+0.811);
}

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

vec3 rail() {
    float t = wave();
    float z = fract(travel)*24.0;
    float x = ribbon(z)+0.473+2.791*(drift-0.5)+0.161*sin(2.0*t);
    float y = 1.577+0.976*(altitude-0.48)+0.119*cos(cp(z)*2.0)+0.073*sin(t);
    return vec3(x,y,z);
}

// The authored pitch and sway stay in the ray. Build the orbit frame
// from heading alone so a turn about world up keeps the horizon level.
vec3 shotAxis(vec3 a) {
    float t = wave();
    float tall = 1.0-smoothstep(0.62,1.51,resolution.x/resolution.y);
    vec2 xz = turn(a.xz,-0.126-0.151*tall+0.036*sin(t+0.691)+0.113*(drift-0.5));
    return vec3(xz.x,a.y,xz.y);
}

vec3 camera() {
    vec3 eye = rail();
    if (!rigChanged()) { return eye; }
    return rigOrigin(eye, shotAxis(vec3(1.0,0.0,0.0)), shotAxis(vec3(0.0,1.0,0.0)), shotAxis(vec3(0.0,0.0,1.0)), 3.2);
}

vec3 viewRay(vec2 uv) {
    float t = wave();
    float tall = 1.0-smoothstep(0.62,1.51,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.21*resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.0057*sin(t*2.0));
    vec2 yz = turn(vec2(p.y,1.046-0.179*tall),0.071+0.071*(altitude-0.48)+0.011*sin(t));
    vec2 xz = turn(vec2(p.x,yz.y),-0.126-0.151*tall+0.036*sin(t+0.691)+0.113*(drift-0.5));
    vec3 ray = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return ray; }
    return rigDirection(ray, shotAxis(vec3(1.0,0.0,0.0)), shotAxis(vec3(0.0,1.0,0.0)), shotAxis(vec3(0.0,0.0,1.0)));
}

vec3 mas() {
    float a = cp(rail().z);
    return vec3(6.37,1.285,15.81-1.413*sin(a));
}
// Slide both maps in whole columns, keeping every root and seed
// in world coordinates, including when travelling past the field.
float columnOffset() {
    if (!rigChanged()) { return 0.0; }
    float x = camera().x;
    return floor((x-clamp(x,-1.25,1.25))*32.0);
}
float anchor() {
    // The cache follows the view. Its origin moves by whole plant rows.
    float row = floor(camera().z*32.0);
    if (!rigChanged()) { return row; }
    float z = viewRay(vec2(0.5)).z;
    float share = sat(0.5-0.671*z/max(1.0,rigFov()));
    return row-2.0*floor(383.0*share);
}
// Solve for the nearest crossing on each bilinear patch, including
// the double root along the skyline of an arch.
float patchTrace(vec3 eye, vec3 ray, float span) {
    float size = 32.0;
    vec2 offset = vec2(575.5-columnOffset(),-0.5-anchor());
    vec2 q = eye.xz*size+offset;
    vec2 v = ray.xz*size;
    vec2 cell = floor(q);
    vec2 positive = step(vec2(0.0),v);
    vec2 side = positive*2.0-vec2(1.0);
    vec2 stride = vec2(1.0)/max(abs(v),vec2(0.000001));
    vec2 edges = abs(positive-fract(q))*stride;
    float entry = 0.0;
    for (int k = 0; k<20; k++) {
        // Offsets span the entire bounded ray interval in both maps.
        int ix = int(cell.x);
        int iz = int(cell.y);
        ivec2 lo = clamp(ivec2(ix,iz),ivec2(0),ivec2(1151,767));
        vec4 corners = texelFetch(patchTex,lo,0);
        if (ix<0) { corners = corners.xxzz; }
        float endT = min(min(edges.x,edges.y),span);
        float lengthT = max(0.0,endT-entry);
        vec2 a = q-cell+entry*v;
        vec2 b = v*lengthT;
        float xy = corners.x+corners.w-corners.y-corners.z;
        vec2 grad = corners.yz-vec2(corners.x);
        float c = eye.y+ray.y*entry-(corners.x+dot(grad,a)+xy*a.x*a.y);
        if (c<=0.0) { return entry; }
        float slope = dot(grad+xy*a.yx,b)-ray.y*lengthT;
        float curve = -xy*b.x*b.y;
        float disc = slope*slope-4.0*c*curve;
        if (disc>=0.0) {
            float den = slope+sqrt(disc);
            if (den>=2.0*c) { return entry+lengthT*(2.0*c/den); }
        }
        if (endT>=span) { break; }
        if (edges.x<edges.y) {
            cell.x += side.x;
            edges.x += stride.x;
        } else {
            cell.y += side.y;
            edges.y += stride.y;
        }
        entry = endT;
    }
    return 211.0;
}

vec4 ceilingAt(vec2 p) {
    vec2 q = vec2(p.x*32.0+576.0-columnOffset(),p.y*32.0-anchor());
    return texelFetch(crestTex,clamp(ivec2(q/6.0),ivec2(0),ivec2(191,127)),0);
}

float groundDepth(vec3 eye, vec3 ray) {
    if (eye.y>1.28 && ray.y>0.171) { return 211.0; }
    float last = min(34.0,23.81/max(0.051,ray.z));
    float offsetZ = (floor(eye.z*32.0)-anchor())/32.0;
    if (offsetZ>0.0) {
        float reach = mix(offsetZ,23.81-offsetZ,step(0.0,ray.z));
        last = min(last,max(0.0,reach)/max(0.0001,abs(ray.z)));
    }
    float start = max(0.15,(eye.y-2.293)/max(0.0001,-ray.y));
    for (int stepId = 0; stepId<24; stepId++) {
        float d = start+float(stepId)*1.46;
        if (d>last) { break; }
        vec4 coarse = ceilingAt(eye.xz+ray.xz*(d+0.73));
        if (eye.y+ray.y*d+min(0.0,ray.y*1.46)>coarse.x+0.0001) { continue; }
        for (int row = 0; row<4; row++) {
            float a = d+float(row)*0.365;
            if (a>=last) { break; }
            vec4 peak = ceilingAt(eye.xz+ray.xz*(a+0.1825));
            vec3 p = eye+ray*a;
            if (p.y+min(0.0,ray.y*0.365)>peak.z+0.0001) { continue; }
            float hit = patchTrace(p,ray,min(last-a,0.365));
            if (hit<1.0) { return a+hit; }
        }
    }
    return 211.0;
}

vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float terrain = groundDepth(eye,ray);
    return vec4(terrain,0.0,0.0,1.0);
}

void main() { fragColor = draw(v_texCoord); }
