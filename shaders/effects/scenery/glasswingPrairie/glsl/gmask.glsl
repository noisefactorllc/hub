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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float gust;
uniform float furl;
uniform sampler2D grangeTex;
out vec4 fragColor;

// Each channel stores an exact mask for a run of windblown culms.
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

bool moved;
float viewShift;
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

vec4 draw(vec2 pixel) {
    moved = rigChanged();
    viewShift = leaving();
    int line = int(pixel.y);
    int sector = int(pixel.x)/128;
    if (sector>0 && viewShift<=0.0) { return vec4(0.0); }
    float x = floor(pixel.x)-128.0*float(sector);
    vec4 bits = vec4(0.0);
    for (int j = 0; j < 4; j++) {
        uint mask = 0u;
        for (int k = 0; k < 12; k++) {
            vec4 b = texelFetch(grangeTex,ivec2(48*sector+12*j+k,line),0);
            if (x+1.001 >= b.x*128.0 && x-0.001 <= b.y*128.0) {
                mask = mask | (1u << uint(2*k));
            }
            if (x+1.001 >= b.z*128.0 && x-0.001 <= b.w*128.0) {
                mask = mask | (2u << uint(2*k));
            }
        }
        bits[j] = float(mask);
    }
    return bits;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
