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
uniform float neon;
uniform float windows;
uniform float vapor;
uniform float traffic;
uniform float rain;
uniform float focus;
uniform sampler2D blocksTex;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
// The view is constant during traversal. Evaluate it once per ray.
bool moved;
float camPhase = 0.0;
vec3 baseEye;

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

float tau() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
vec3 camera() {
    float t = camPhase;
    return vec3(1.397*(travel-0.5)+0.143*sin(2.0*t),1.921+1.064*altitude+0.079*sin(t),1.217*(approach-0.5));
}

vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}
vec3 viewRay(vec2 uv) {
    float t = camPhase;
    float tall = 1.0-smoothstep(0.63,1.57,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.271);
    p = turn(p,0.069+0.021*sin(t)+0.011*sin(3.0*t));
    vec2 yz = turn(vec2(p.y,1.018-0.249*tall),0.121+0.118*altitude+0.013*sin(2.0*t));
    vec2 xz = turn(vec2(p.x,yz.y),-0.063*(travel-0.5)+0.039*sin(t)+0.113*tall);
    return normalize(vec3(xz.x,yz.x,xz.y));
}
// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station() {
    vec3 eye = baseEye;
    if (moved) {
        mat3 axes = level(viewRay(vec2(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],6.0);
    }
    return eye;
}
// Each word holds a conservative list of facades for a horizontal fan of rays.
vec4 draw(vec2 pixel) {
    moved = rigChanged();
    camPhase = tau();
    baseEye = camera();
    float left = (floor(pixel.x)-256.0)/192.0;
    float right = left+1.0/192.0;
    if (pixel.x < 1.0) { left = -20.0; }
    if (pixel.x > 511.0) { right = 20.0; }
    vec3 eye = station();
    vec4 mask = vec4(0.0);
    int page = int(pixel.y);
    float ahead = 1.0;
    if (moved) {
        // Rows 0 and 1 look ahead, 2 and 3 back. Rows 4 to 7 hold the half
        // of the city behind such a ray, for an eye that stands beyond it.
        int way = page/2;
        page = page%2;
        if (way == 1 || way == 2) { eye = vec3(eye.xy,-eye.z); }
        if (way > 1) { ahead = -1.0; }
        if (pixel.x < 1.0) { left = -20000.0; }
        if (pixel.x > 511.0) { right = 20000.0; }
        if (way == 4) {
            // Row 8 tells whether the eye stands in a tower.
            for (int i = 0; i < 192; i++) {
                vec4 box = texelFetch(blocksTex,ivec2(0,i),0);
                vec4 info = texelFetch(blocksTex,ivec2(1,i),0);
                if (abs(eye.x-box.x) < box.z && abs(abs(eye.z)-box.y) < box.w && eye.y < info.x) { return vec4(1.0); }
            }
            return vec4(0.0);
        }
    } else if (page > 1) { return vec4(0.0); }
    for (int k = 0; k < 4; k++) {
        uint bits = 0u;
        for (int j = 0; j < 24; j++) {
            int i = page*96+k*24+j;
            vec4 box = texelFetch(blocksTex,ivec2(0,i),0);
            vec2 q = box.xy-eye.xz;
            float slack = 0.021*q.y;
            if (moved) {
                q.y *= ahead;
                slack = 0.021*abs(q.y)+0.01;
                if (q.y+box.w < 0.0) { continue; }
            }
            if (q.x+box.z < left*q.y-abs(left)*box.w-slack) { continue; }
            if (q.x-box.z > right*q.y+abs(right)*box.w+slack) { continue; }
            bits = bits | (1u << uint(j));
        }
        mask[k] = float(bits);
    }
    return mask;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
