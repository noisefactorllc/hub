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
uniform float rain;
uniform float lanterns;
uniform float mist;
uniform float wind;
uniform float focus;
uniform sampler2D stemTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float pathX(float z) {
    float a = z*(TAU/PERIOD_Z);
    return 0.807*sin(a+0.21)-0.339*cos(2.0*a+0.32)+0.16*sin(3.0*a-1.13);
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

vec3 trail(float t) {
    float z = fract(time)*PERIOD_Z+1.46*(approach-0.5);
    float bob = 0.026*sin(4.0*t);
    return vec3(pathX(z)+0.63*(travel-0.5),1.473+0.37*(altitude-0.5)+bob,z);
}

mat3 groveAxes(float t) {
    vec3 eye = trail(t);
    vec3 aim = vec3(pathX(eye.z+9.46),1.85+0.28*(altitude-0.5),eye.z+9.46);
    vec3 f = normalize(aim-eye);
    vec3 r = normalize(cross(vec3(0.0,1.0,0.0),f));
    return mat3(r,cross(f,r),f);
}

vec3 camera(float t) {
    vec3 eye = trail(t);
    if (rigChanged()) {
        mat3 axes = groveAxes(t);
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],3.65);
    }
    return eye;
}

mat3 groveFrame(float t) {
    mat3 a = groveAxes(t);
    return mat3(rigDirection(a[0],a[0],a[1],a[2]),rigDirection(a[1],a[0],a[1],a[2]),rigDirection(a[2],a[0],a[1],a[2]));
}

// Every ray through the centreline lies in the plane of the cane and
// the camera. Expand that plane by the radius at the nearest possible
// depth, then by the support of a whole tile in the plane normal.
vec4 draw(vec2 pixel) {
    int id = int(pixel.x);
    vec3 eye = camera(TAU*fract(time));
    if (pixel.y>1.0) { eye.y = -eye.y; }
    vec4 a = texelFetch(stemTex,ivec2(id,0),0)-vec4(eye,0.0);
    vec4 b = texelFetch(stemTex,ivec2(id,1),0)-vec4(eye,0.0);
    // A reflected eye needs the vertical reflection before projection.
    // Apply it to both the coarse boxes and the cane tangent planes.
    if (rigChanged()) {
        mat3 axes = transpose(groveFrame(TAU*fract(time)));
        if (pixel.y>1.0) { a.y = -a.y; b.y = -b.y; }
        a = vec4(axes*a.xyz,a.w);
        b = vec4(axes*b.xyz,b.w);
    }
    float z = min(a.z-a.w,b.z-b.w);
    if (z<0.025) { return vec4(0.0,0.0,0.0,1.0); }
    vec3 normal = cross(a.xyz,b.xyz);
    vec2 stepSize = normal.xy/vec2(22.5,21.6);
    float pad = dot(abs(stepSize),vec2(0.501));
    float width = (max(a.w,b.w)+0.003)*length(normal)/z;
    return vec4(stepSize,normal.z,pad+width);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
