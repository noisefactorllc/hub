#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float blossom;
uniform float sunbeams;
uniform float breeze;
uniform float moss;
uniform float petals;
uniform float drift;
uniform float warmth;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sq(float a) { return a*a; }

// Only integral row names come through here. Division followed by
// fract can round a row down by one after the walk wraps.
float wrap(float z) { return z-24.0*floor((z+0.5)/24.0); }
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

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}


// Move the origin of the repeating scene, including the geometry caches.
// The camera stays at local z = 0 in the ray and tile passes.
float walk() {
    if (!rigChanged()) { return 24.0*fract(travel); }
    float advance = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5).z;
    return 24.0*fract(travel+advance/24.0);
}

float bendX(float z) {
    float a = z*0.2617993878;
    return 1.117*sin(a)-0.351*cos(2.0*a+0.45);
}

// Sections of the frame, braces, split rails, climbing lianas and trunks.
// A bay follows the chord through two consecutive path stations.
vec3 liana(float side, float z, float a, float h, float start) {
    float angle = 1.737*h+0.37*sin(h*3.117+a)+start;
    float r = 0.156+0.021*sin(h*4.11+a);
    return vec3(bendX(z)+side*2.18+r*cos(angle),h,z-walk()+r*sin(angle));
}

vec4 draw(vec2 pixel) {
    float layer = floor(pixel.y/48.0);
    float j = floor(pixel.y)-layer*48.0;
    float z = 3.0*(floor(walk()/3.0)+layer);
    float side = 1.0-4.0*fract(j*0.5);
    float a = hashCell(ivec2(vec2(wrap(z),side)));
    float b = hashCell(ivec2(vec2(wrap(z)+1.0,j)));
    vec3 p = vec3(bendX(z),0.0,z-walk());
    vec3 q = vec3(bendX(z+3.0),0.0,z+3.0-walk());
    vec3 lo = p+vec3(side*2.18,-0.17,0.0);
    vec3 hi = lo+vec3(0.0,3.37,0.0);
    vec2 r = vec2(0.123);
    float kind = 0.0;
    if (j>=2.0 && j<4.0) {
        lo = p+vec3(2.18*side,2.091,0.0);
        hi = p+vec3(1.16*side,3.109,0.0);
        r = vec2(0.077,0.061);
        kind = 1.0;
    } else if (j>=4.0 && j<6.0) {
        lo = p+vec3(-2.491,3.087,0.063*side);
        hi = p+vec3(2.491,3.087,0.063*side);
        r = vec2(0.061,0.093);
        kind = 1.0;
    } else if (j>=6.0 && j<11.0) {
        vec3 off = vec3((j-8.0)*1.09,3.197,0.0);
        lo = p+off;
        hi = q+off;
        r = vec2(0.065,0.073);
        kind = 1.0;
    } else if (j>=11.0 && j<15.0) {
        vec3 off = vec3(side*2.193,0.84+0.811*step(13.0,j),0.0);
        lo = p+off;
        hi = q+off;
        r = vec2(0.049,0.057);
        kind = 1.0;
    } else if (j>=15.0 && j<18.0) {
        float dz = 0.75*(j-14.0);
        vec3 mid = mix(p,q,dz/3.0);
        lo = mid+vec3(-2.39,3.267,0.0);
        hi = mid+vec3(2.39,3.267,0.0);
        r = vec2(0.037,0.041);
        kind = 1.0;
    } else if (j>=18.0 && j<42.0) {
        float h = floor((j-18.0)/2.0)*0.262;
        lo = liana(side,z,a,h-0.023,a*7.1);
        hi = liana(side,z,a,h+0.285,a*7.1);
        r = vec2(0.023+0.011*b+0.009*(1.0-h/3.1));
        kind = 2.0;
    } else if (j>=42.0) {
        float dz = 0.5*(j-42.0)+0.47*b;
        lo = p+vec3(side*(3.09+3.31*b),-0.03,dz);
        hi = lo+vec3(1.41*(a-0.5),5.73+3.9*b,1.19*(b-0.5));
        r = vec2(0.081+0.17*sq(a));
        kind = 3.0;
    }
    vec3 along = normalize(hi-lo);
    vec3 right = vec3(1.0,0.0,0.0);
    if (abs(along.y)<0.98) { right = normalize(cross(along,vec3(0.0,1.0,0.0))); }
    vec3 outwards = normalize(cross(right,along));
    right = cross(along,outwards);
    if (pixel.x<1.0) { return vec4(0.5*(lo+hi),kind); }
    if (pixel.x<2.0) { return vec4(right,r.x); }
    if (pixel.x<3.0) { return vec4(outwards,r.y); }
    return vec4(along,0.5*length(hi-lo)+0.009);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
