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

// Integer avalanche keeps the same masonry and rock field on both backends.
float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float strata(vec2 origin) {
    vec2 p = origin;
    float v = 0.0;
    float a = 0.52;
    for (int i = 0; i < 5; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

// One row per distant range. The view direction along X is shared
// by all pixels in a screen column, even on a portrait canvas.
vec4 draw(vec2 pixel) {
    float orbit = sin(6.28318530718*fract(time));
    float eyeX = (travel-0.5)*72.0;
    float film = (pixel.x/resolution.x-0.5)*max(resolution.x/resolution.y,1.37);
    float viewX = (film-0.002*eyeX+0.09*orbit)/1.13;
    float k = floor(pixel.y);
    // Store successive quarters of the panorama in separate rows.
    // The authored shot uses only the first set of rows.
    float sector = floor(k/3.0);
    if (sector > 0.0 && !rigChanged()) { return vec4(0.0); }
    k -= 3.0*sector;
    float x = viewX+eyeX/(165.0-32.0*k)+k*9.3;
    // For the rig, cache by azimuth so pitch and roll can share a ridge
    // without shearing it across the image. Outside the forward view,
    // bend the noise domain around the camera instead of repeating it.
    float arc = 0.0;
    if (sector > 0.0) {
        float theta = ((sector-1.0+pixel.x/resolution.x)*0.25-0.5)*6.28318530718;
        vec2 dir = vec2(sin(theta),cos(theta));
        vec2 position = rigOrigin(vec3((travel-0.5)*72.0,1.9+3.9*altitude,(approach-0.5)*10.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0).xz;
        float dist = 165.0-32.0*k;
        float wrap = 1.0-smoothstep(0.18,0.71,dir.y);
        float projected = dir.x/max(0.36,dir.y);
        vec2 offset = (position-vec2(0.0,(approach-0.5)*10.0))/dist;
        x = mix(projected,1.48*dir.x,wrap)+offset.x+k*9.3;
        arc = wrap*((1.0-dir.y)*1.35+offset.y);
    }
    float ridge = strata(vec2(5.0*x,12.0+k+5.0*arc));
    float ruins = hashCell(ivec2(vec2(floor(x*230.0),k+floor(arc*230.0))));
    float tower = pow(ruins,8.0);
    float shelf = strata(vec2(6.3*x-0.45*k,12.1-k+6.3*arc));
    float mesa = smoothstep(0.51,0.583,shelf);
    float escarpment = 0.051*mesa*(1.0-0.3*k);
    float edge = 0.18*ridge-0.051-0.023*k+0.028*tower;
    edge += escarpment+0.036*smoothstep(0.34,0.78,shelf);
    return vec4(x,edge,tower,shelf);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
