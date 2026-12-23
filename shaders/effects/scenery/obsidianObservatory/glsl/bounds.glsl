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

const float PI = 3.14159265359;
const float TAU = 6.28318530718;

float clockPhase() { return TAU*fract(time); }

vec3 radial(float az) { return vec3(sin(az),0.0,cos(az)); }

// Both the wall lining and the furniture use the same wrapped bay index.

vec3 camera() {
    float ang = 0.74*(orbit-0.5);
    return -6.52*radial(-ang)+vec3(0.0,2.29+0.83*(altitude-0.5)+0.051*sin(clockPhase()),0.0);
}

vec3 ahead(vec3 eye) {
    return normalize(vec3(0.0,3.294+0.24*(altitude-0.5),0.0)-eye);
}
vec3 mount(vec3 eye) {
    vec3 facing = normalize(ahead(eye)*vec3(1.0,0.0,1.0));
    vec3 x = normalize(vec3(facing.z,0.0,-facing.x));
    return rigOrigin(eye,x,cross(facing,x),facing,5.6);
}
vec3 rotateMount(vec3 v,vec3 eye) {
    vec3 facing = normalize(ahead(eye)*vec3(1.0,0.0,1.0));
    vec3 x = normalize(vec3(facing.z,0.0,-facing.x));
    return rigDirection(v,x,cross(facing,x),facing);
}


// Project a conservative box into the view and the floor mirror.
vec4 draw(vec2 pixel) {
    int i = int(pixel.y);
    vec4 c = texelFetch(poseTex,ivec2(0,i),0);
    if (pixel.x<1.0) { return c; }
    vec4 u = texelFetch(poseTex,ivec2(1,i),0);
    vec4 v = texelFetch(poseTex,ivec2(2,i),0);
    vec4 w = texelFetch(poseTex,ivec2(3,i),0);
    vec3 r = abs(u.xyz)*u.w+abs(v.xyz)*v.w+abs(w.xyz)*w.w+vec3(0.0001);
    if (pixel.x<2.0) { return vec4(r,0.0); }
    vec3 eye = camera();
    vec3 fwd = ahead(eye);
    vec3 right = normalize(vec3(fwd.z,0.0,-fwd.x));
    vec3 up = cross(fwd,right);
    if (rigChanged()) {
        right = rotateMount(right,eye);
        up = rotateMount(up,eye);
        fwd = rotateMount(fwd,eye);
        eye = mount(eye);
    }
    if (pixel.x<4.0) {
        if (pixel.x>3.0) { c.y = -c.y; }
        vec3 p = c.xyz-eye;
        return vec4(dot(p,right),dot(p,up),dot(p,fwd),0.0);
    }
    return vec4(dot(abs(right),r),dot(abs(up),r),dot(abs(fwd),r),0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
