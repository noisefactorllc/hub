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
uniform float flowers;
uniform float breeze;
uniform float sunlight;
uniform float petals;
uniform float wetness;
uniform float lamps;
uniform sampler2D woodTex;
out vec4 fragColor;

float season() { return 6.28318530718*fract(time); }
float street(float z) {
    float a = 6.28318530718 * fract(z / 40.0);
    return 0.78 * sin(a - 0.17) + 0.14 * cos(a * 2.0 + 1.271);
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

vec3 rigFrame(vec3 p) {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3(1.0,1.0,-1.0);
}

vec3 authoredEye() {
    float z = 40.0*fract(travel);
    return vec3(street(z)-0.711+1.291*(approach-0.5),0.974+0.966*altitude+0.039*sin(4.0*season()),z);
}
vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    vec3 eye = rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.11);
    // Follow the grade below the kerb and clear the balconies on a lateral crane.
    float grade = 0.201+12.21*smoothstep(5.81,8.31,abs(eye.x));
    float lift = max(0.0,0.91-abs(eye.y-grade));
    eye.y = max(eye.y,grade)+lift*lift/3.64;
    eye.z = 40.0*fract(eye.z/40.0);
    return eye;
}
vec4 draw(vec2 pixel) {
    int tree = int(pixel.x)/56;
    vec2 intervals = vec2(28.0,23.0);
    float mirrorEye = step(46.0,pixel.y);
    vec2 tile = floor(pixel)-vec2(56.0*float(tree),46.0*mirrorEye);
    float dy = 2.0*camera().y*mirrorEye;
    vec2 lo = tile/intervals-vec2(1.0);
    vec2 hi = lo+vec2(1.0)/intervals;
    vec2 low = vec2(1.0)-abs(lo);
    vec2 high = vec2(1.0)-abs(hi);
    vec2 h = sqrt(high*high+hi*hi);
    vec2 l = sqrt(low*low+lo*lo);
    vec4 words = vec4(0.0);
    float reach = 64.0+55.0*(1.0-smoothstep(0.36,0.85,rigFov()));
    // Each bit also covers the same branch one avenue length behind the eye.
    bool bothWays = rigChanged() && texelFetch(woodTex,ivec2(0,2*tree),0).z>8.0;
    for (int lane = 0; lane < 4; lane++) {
        uint mask = 0u;
        for (int j = 0; j < 24; j++) {
            int k = 24*lane+j;
            for (int copyIndex = 0; copyIndex < 4; copyIndex++) {
                if (copyIndex >= 2 && rigFov()>=0.85) { break; }
                if (copyIndex == 1 && !bothWays) { continue; }
                vec4 a = texelFetch(woodTex,ivec2(k,2*tree),0);
                vec4 b = texelFetch(woodTex,ivec2(k,2*tree+1),0);
                // On a long lens include the next grove in each direction.
                float shiftZ = 0.0;
                if (copyIndex == 1) { shiftZ = -80.0; }
                if (copyIndex == 2) { shiftZ = 80.0; }
                if (copyIndex == 3) {
                    shiftZ = -80.0;
                    if (bothWays) { shiftZ -= 80.0; }
                }
                a.z += shiftZ;
                b.z += shiftZ;
                a.y += dy;
                b.y += dy;
                if (rigChanged()) {
                    a.y *= 1.0-2.0*mirrorEye;
                    b.y *= 1.0-2.0*mirrorEye;
                    a = vec4(rigFrame(a.xyz),a.w);
                    b = vec4(rigFrame(b.xyz),b.w);
                    a.y *= 1.0-2.0*mirrorEye;
                    b.y *= 1.0-2.0*mirrorEye;
                }
                if (k>=44 && k<90) { b.w *= 0.73+0.391*flowers; }
                if (max(a.z+a.w,b.z+b.w)<0.0 || min(a.z-a.w,b.z-b.w)>reach) { continue; }
                vec2 nearL = max(a.xy*low-a.z*lo+l*a.w,b.xy*low-b.z*lo+l*b.w);
                vec2 nearR = max(a.z*hi-a.xy*high+h*a.w,b.z*hi-b.xy*high+h*b.w);
                if (min(min(nearL.x,nearL.y),min(nearR.x,nearR.y))> -0.021) {
                    mask = mask | (1u<<uint(j));
                }
            }
        }
        words[lane] = float(mask);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
