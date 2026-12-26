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
uniform float wind;
uniform float lamps;
uniform float wetness;
uniform float twilight;
uniform float focus;
uniform float motes;
uniform highp sampler2D loomTex;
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

vec3 rigFrame(vec3 p) {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3(1.0/rigFov(),1.0/rigFov(),-1.0);
}

vec3 authoredEye() {
    float t = 6.28318531*fract(time);
    return vec3(0.16*(travel-0.5)+0.071*sin(2.0*t),1.46+0.33*(altitude-0.5)+0.038*sin(3.0*t),0.681*(approach-0.5)-0.521);
}
vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    return rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),3.2);
}

vec4 draw(vec2 pixel) {
    int k = int(floor(pixel.x));
    int y = int(floor(pixel.y));
    int sheet = y/6;
    int row = y-sheet*6;
    vec3 eye = camera();
    vec2 lo = vec2(99.0);
    vec2 hi = vec2(-99.0);
    vec3 lower = vec3(1e6);
    vec3 upper = vec3(-1e6);
    for (int i = 0; i < 5; i++) {
        for (int j = 0; j < 5; j++) {
            vec3 p = texelFetch(loomTex,ivec2(4*k+i,25*sheet+4*row+j),0).xyz-eye;
            p = rigFrame(p);
            lower = min(lower,p);
            upper = max(upper,p);
            if (p.z<=0.0001) { continue; }
            vec2 h = p.xy/p.z;
            lo = min(lo,h);
            hi = max(hi,h);
        }
    }
    // A patch entirely behind the eye cannot contribute. For one
    // crossing the eye plane, keep only the slopes its hull can reach.
    if (upper.z<=0.0) { return vec4(99.0,99.0,-99.0,-99.0); }
    if (lower.z<=0.0001) {
        lo = min(lower.xy/upper.z,lower.xy*1e6);
        hi = max(upper.xy/upper.z,upper.xy*1e6);
    }
    return vec4(lo,hi);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
