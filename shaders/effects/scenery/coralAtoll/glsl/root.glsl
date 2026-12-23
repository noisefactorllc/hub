#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float sunbeams;
uniform float caustics;
uniform float coral;
uniform float clarity;
uniform float surface;
uniform sampler2D bedTex;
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

vec4 bedLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(bedTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(bedTex,a,0),texelFetch(bedTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(bedTex,a+ivec2(0,1),0),texelFetch(bedTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float wrapMod(float x, float m) { return x-m*floor(x/m); }

float bend(float z) {
    float p = z*0.3490658504;
    return 0.303*sin(p)+0.188*cos(2.0*p+1.34)+0.043*sin(5.0*p);
}
vec3 rail() {
    float z = 18.0*fract(travel);
    return vec3(bend(z)+(drift-0.5)*0.93,1.837+1.13*(altitude-0.5),z);
}
vec3 camera() {
    if (!rigChanged()) { return rail(); }
    return rigOrigin(rail(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.32);
}

vec4 bedAt(vec2 p) {
    return bedLinear(vec2(clamp(0.5+p.x/9.6,0.001,0.999),(fract(p.y/18.0)*1080.0+1.0)/1082.0));
}

// Anchor colonies in staggered shelves on the measured reef surface.
// Each root and its whole family share a wrap in front of the swimmer.
vec4 draw(vec2 pixel) {
    float i = floor(pixel.y);
    float row = floor(i/6.0);
    float side = 1.0-4.0*fract(i*0.5);
    float tier = floor((i-6.0*row)*0.5);
    vec2 id = vec2(i,13.0);
    float seed = hashCell(ivec2(id));
    float hue = hashCell(ivec2(id+vec2(60.0)));
    float z = (row+0.53*tier+0.31*side+0.72*seed)*1.125;
    float x = bend(z)+side*(1.479+0.616*tier+0.316*hashCell(ivec2(id+vec2(16.0))));
    float y = bedAt(vec2(x,z)).x;
    float size = (0.449+0.322*hashCell(ivec2(id+vec2(24.0))))*(0.65+0.48*coral);
    float kind = hashCell(ivec2(id+vec2(72.0)));
    if (tier<0.5 && kind<0.235) { size *= 0.819; }
    size *= 1.0+0.071*tier;
    if (tier<0.5 && kind>=0.235 && kind<0.394) { kind = 0.531+0.36*seed; }
    if (tier>0.5 && tier<1.5 && seed<0.313) { kind = 0.131; }
    float dz = wrapMod(z-camera().z+1.34,18.0)-1.34;
    if (pixel.x<1.0) {
        return vec4(x,y-0.121,camera().z+dz,size);
    }
    return vec4(seed,hue,kind,side);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
