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
uniform float dawn;
uniform float patina;
uniform float mist;
uniform float rings;
uniform float ripples;
uniform float petals;
uniform float motes;
uniform float focus;
uniform sampler2D bedsTex;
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
float ridge(float d, float w) { return exp(-sq(d/w)); }
float flank(float x) { return mix(-1.0,1.0,step(0.0,x)); }
vec3 safeUnit(vec3 p) { return p*inversesqrt(max(1.0e-12,dot(p,p))); }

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

float clockPhase() { return 6.28318530718*fract(time); }
vec3 camera() {
    float t = clockPhase();
    return vec3((travel-0.5)*1.72,0.638+0.29*(altitude-0.5)+0.033*sin(3.0*t),1.96*(approach-0.5));
}

vec3 viewRay(vec2 uv) {
    float t = clockPhase();
    float upright = 1.0-smoothstep(0.6,1.48,resolution.x/resolution.y);
    vec2 p = turn((uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.16),0.014*sin(2.0*t));
    vec2 yz = turn(vec2(p.y,0.989+0.028*upright),-0.096-0.068*upright+0.016*cos(2.0*t));
    vec2 xz = turn(vec2(p.x,yz.y),0.084*(travel-0.5)-0.205*upright+0.014*sin(t));
    return normalize(vec3(xz.x,yz.x,xz.y));
}
// Yaw defines the axes of the valley. The small pitch and roll
// still belong to the camera on board.
vec3 heading(vec3 forward) {
    return normalize(vec3(forward.x,0.0,forward.z));
}
vec3 station(vec3 eye) {
    if (!rigChanged()) { return eye; }
    vec3 ahead = heading(viewRay(vec2(0.5)));
    return rigOrigin(eye,vec3(ahead.z,0.0,-ahead.x),vec3(0.0,1.0,0.0),ahead,4.2);
}

vec3 sunway() {
    return normalize(vec3(-0.367,0.142+0.168*dawn,1.0));
}

// Project conservative bounds into slope bins for both the eye and
// its mirror. An RGBA32F texel stores independent exact integer masks.
vec4 draw(vec2 pixel) {
    vec3 eye = station(camera());
    vec2 lo = floor(pixel)/vec2(32.0,64.0)-vec2(2.0,0.0);
    vec2 hi = lo+vec2(0.03125,0.015625);
    vec4 words = vec4(0.0);
    for (int lane = 0; lane<4; lane++) {
        uint bits = 0u;
        for (int j = 0; j<20; j++) {
            int i = 20*lane+j;
            vec4 body = texelFetch(bedsTex,ivec2(0,i),0);
            vec4 wing = texelFetch(bedsTex,ivec2(1,i),0);
            float r = max(body.w*1.289,0.233*abs(wing.w));
            float h = max(0.027+1.29*wing.y+1.57*wing.z,0.016+0.411*abs(wing.w));
            vec2 low = vec2(body.x-eye.x,eye.y)-vec2(r,h);
            vec2 high = vec2(body.x-eye.x,eye.y)+vec2(r,h);
            float nearZ = max(0.0,body.z-eye.z-r);
            float farZ = body.z-eye.z+r;
            vec2 left = min(lo*nearZ,lo*farZ);
            vec2 right = max(hi*nearZ,hi*farZ);
            if (high.x>=left.x && high.y>=left.y && low.x<=right.x && low.y<=right.y) {
                bits = bits | (1u<<uint(j));
            }
        }
        words[lane] = float(bits);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
