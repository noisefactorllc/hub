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
uniform float sundial;
uniform float moon;
uniform float brine;
uniform float polish;
uniform float encounter;
uniform float exposureLevel;
uniform sampler2D profileTex;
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

float phase() { return 6.28318530718*fract(time); }
float mile() { return 144.0*fract(time); }
vec3 camera() {
    float t = phase();
    return vec3(0.51*(travel-0.5)+0.087*sin(4.0*t),1.473+0.57*(altitude-0.5)+0.029*sin(8.0*t),mile());
}

// Keep the observation car and train in railway coordinates.
// Only the eye and its angular culling table follow the rig.
vec3 heading(float t) {
    float angle = -0.406-0.105*(travel-0.5)+0.079*sin(t);
    return vec3(-sin(angle),0.0,cos(angle));
}
vec3 carriageEye() {
    vec3 eye = camera();
    if (!rigChanged()) { return eye; }
    vec3 ahead = heading(phase());
    vec3 right = vec3(ahead.z,0.0,-ahead.x);
    return rigOrigin(eye,right,vec3(0.0,1.0,0.0),ahead,2.4);
}

// Project constant extrusion bounds into the cross-section of
// the guideway. Inflate each by the maximum angular error of the bin.
vec4 draw(vec2 pixel) {
    vec2 eye = carriageEye().xy;
    float angle = (pixel.x/2048.0-0.5)*6.28318530718;
    vec2 ray = vec2(sin(angle),-cos(angle));
    vec2 side = vec2(-ray.y,ray.x);
    uint mask = 0u;
    for (int k = 0; k<32; k++) {
        vec4 shape = texelFetch(profileTex,ivec2(k,0),0);
        vec2 offset = shape.xy-eye;
        float error = (length(offset)+length(shape.zw))*0.00165+0.00012;
        float nearSide = abs(dot(side,offset))-dot(abs(side),shape.zw);
        float ahead = dot(ray,offset)+dot(abs(ray),shape.zw);
        if (nearSide<=error && ahead>=-error) { mask |= 1u<<uint(k); }
    }
    return vec4(float(mask&65535u),float(mask>>16u),0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
