#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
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
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float season() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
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
    float id = floor(pixel.x);
    float seed = hashCell(ivec2(vec2(id,3.0)));
    float randomZ = hashCell(ivec2(vec2(id,181.0)));
    float cycle = 2.0+floor(4.0*hashCell(ivec2(vec2(id,51.0))));
    float life = fract(seed+fract(time)*cycle);
    float angle = 6.28318531*life;
    float sway = season()*3.0+11.7*seed;
    float z = 40.0*randomZ+0.481*cos(sway)+0.417*sin(angle*2.0);
    float x = 9.7*(hashCell(ivec2(vec2(id,41.0)))-0.5)+street(z);
    x += 0.317*cos(angle*2.0)+breeze*(1.7*life+0.617*sin(sway+angle));
    float y = 4.71-4.591*life+0.143*sin(angle*3.0+sway);
    vec3 eye = camera();
    float dz = 40.0*fract((z-eye.z+3.0)/40.0)-3.0;
    float alpha = smoothstep(0.0,0.11,life)*(1.0-smoothstep(0.87,1.0,life));
    // The reverse view can see the adjacent period of the same flight.
    // Retain its full life envelope until the ray selects that period.
    if (!rigChanged()) { alpha *= smoothstep(0.41,1.3,dz)*(1.0-smoothstep(22.0,34.0,dz)); }
    return vec4(x-eye.x,y-eye.y,dz,alpha);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
