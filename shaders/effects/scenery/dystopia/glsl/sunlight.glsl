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
uniform float rift;
uniform float sunHeight;
uniform float dust;
uniform float wind;
uniform float ash;
uniform float unfold;
uniform float upheaval;
uniform float particles;
uniform float focus;
uniform float aperture;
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

uniform sampler2D blockTex;
uniform sampler2D boundsTex;

// Intersect tight group bounds before projecting a ray into each solid.
// Return the entry distance and block index. A negative index means sky.
vec2 city(vec3 eye, vec3 ray, float limit) {
    vec2 best = vec2(limit,-1.0);
    vec3 inv = vec3(1.0)/(ray+vec3(0.0000001));
    for (int g = 0; g < 16; g++) {
        vec4 lo = texelFetch(boundsTex,ivec2(0,g),0);
        vec4 hi = texelFetch(boundsTex,ivec2(1,g),0);
        vec3 a = (lo.xyz-eye)*inv;
        vec3 b = (hi.xyz-eye)*inv;
        vec3 entry = min(a,b);
        vec3 leave = max(a,b);
        float start = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(leave.x,min(leave.y,leave.z))) { continue; }
        for (int i = int(lo.w); i < int(hi.w); i++) {
            vec3 p = eye-texelFetch(blockTex,ivec2(0,i),0).xyz;
            vec4 u = texelFetch(blockTex,ivec2(1,i),0);
            vec4 v = texelFetch(blockTex,ivec2(2,i),0);
            vec4 w = texelFetch(blockTex,ivec2(3,i),0);
            vec3 o = vec3(dot(u.xyz,p),dot(v.xyz,p),dot(w.xyz,p));
            vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
            vec3 size = vec3(u.w,v.w,w.w);
            vec3 reciprocal = vec3(1.0)/(d+vec3(0.0000001));
            vec3 front = -o*reciprocal-size*abs(reciprocal);
            vec3 back = -o*reciprocal+size*abs(reciprocal);
            float t = max(front.x,max(front.y,front.z));
            if (t > 0.001 && t < best.x && t <= min(back.x,min(back.y,back.z))) {
                best = vec2(t,float(i));
            }
        }
    }
    return best;
}

// Look back from the disc along the light direction. A snapped frustum
// keeps the shadow grid fixed in world space as the camera passes through.
vec4 draw(vec2 pixel) {
    vec2 solar = vec2(0.201,0.113+0.30*sunHeight);
    vec2 base = (pixel-vec2(256.0,128.0))*0.125;
    base.x += floor((travel-0.5)*576.0)*0.125;
    if (rigChanged()) {
        base.x += floor(rigOrigin(vec3((travel-0.5)*72.0,1.9+3.9*altitude,(approach-0.5)*10.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0).x*8.0)*0.125-floor((travel-0.5)*576.0)*0.125;
    }
    vec3 eye = vec3(base+solar*128.0,128.0);
    vec2 hit = city(eye,-vec3(solar,1.0),144.0);
    float depth = 128.0-hit.x;
    // A miss must not cast a shadow across the far side of the basin.
    if (hit.y < 0.0) { depth = -1000.0; }
    return vec4(depth,0.0,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
