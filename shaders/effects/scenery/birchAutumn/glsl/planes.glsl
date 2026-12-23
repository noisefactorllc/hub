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
uniform float canopy;
uniform float sunbeams;
uniform float leaves;
uniform float mist;
uniform float warmth;
uniform sampler2D branchTex;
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

const float TAU = 6.28318530718;
const float PERIOD_Z = 32.0;

float trail(float z) {
    float a = z*TAU/PERIOD_Z;
    return 1.66*sin(a-0.16)-0.691*cos(2.0*a+0.62)+0.236*cos(3.0*a+0.74);
}
vec3 walker() {
    float z = PERIOD_Z*fract(travel);
    float t = TAU*fract(time);
    float x = trail(z)+1.18*(drift-0.5)+0.045*sin(2.0*t);
    return vec3(x,1.371+0.051*cos(3.0*t)+0.67*(altitude-0.5),z);
}
vec3 viewRay(vec2 uv) {
    vec3 eye = walker();
    vec2 film = (uv-vec2(0.5))*resolution/max(1.0,min(resolution.y,1.24*resolution.x));
    vec3 f = normalize(vec3(trail(eye.z+7.7)-eye.x,0.044+0.17*(altitude-0.5),8.94));
    vec3 r = normalize(cross(vec3(0.0,1.0,0.0),f));
    return normalize(f*0.935+r*film.x+cross(f,r)*film.y);
}
// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station() {
    vec3 eye = walker();
    if (rigChanged()) {
        mat3 axes = level(viewRay(vec2(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],5.0);
    }
    return eye;
}
// The axes of the image tiles. The shot counts them along the trail, a free
// view along its own film.
mat3 lens() {
    if (!rigChanged()) { return mat3(1.0,0.0,0.0,0.0,1.0,0.0,0.0,0.0,1.0); }
    vec3 eye = walker();
    vec3 f = normalize(vec3(trail(eye.z+7.7)-eye.x,0.044+0.17*(altitude-0.5),8.94));
    vec3 r = normalize(cross(vec3(0.0,1.0,0.0),f));
    mat3 axes = level(viewRay(vec2(0.5)));
    return mat3(rigDirection(r,axes[0],axes[1],axes[2]),rigDirection(cross(f,r),axes[0],axes[1],axes[2]),
        rigDirection(f,axes[0],axes[1],axes[2]));
}
vec3 inLens(vec3 v) {
    mat3 axes = lens();
    return vec3(dot(v,axes[0]),dot(v,axes[1]),dot(v,axes[2]));
}
// Share of the tiles per unit of slope, so they just cover the film.
vec2 spread() {
    if (!rigChanged()) { return vec2(0.3125,0.45); }
    return vec2(0.915)*max(1.0,min(resolution.y,1.24*resolution.x))/(resolution*rigFov());
}
// For a free eye the grove goes on to both sides, in half strips of 17.59 m.
// Four of them stand around the eye. Even ones lie to the right of a trail.
float stripOf(int groupId) { return floor(station().x/17.59-0.5)-1.0+float(groupId%4); }
float shiftOf(int groupId) {
    if (!rigChanged()) { return 0.0; }
    return 35.18*floor((stripOf(groupId)+1.0)*0.5);
}
bool bearing(int id) {
    int s = id%64;
    if (s<32) { return s==3 || (s>=8 && (s-8)%3>0); }
    return s%8>=3;
}
float extent(int id) {
    if (id%64>=32) { return 1.19; }
    return 0.785;
}

// Maximal angular distance from the plane of the branch. Project the
// ellipsoidal support of the canopy on the same plane as its limb.
vec4 draw(vec2 pixel) {
    ivec2 index = ivec2(int(pixel.x),2*int(pixel.y));
    vec3 eye = station()-vec3(shiftOf(int(pixel.x)/64+24*int(pixel.y)),0.0,0.0);
    vec4 a = texelFetch(branchTex,index,0)-vec4(eye,0.0);
    vec4 b = texelFetch(branchTex,index+ivec2(0,1),0)-vec4(eye,0.0);
    vec3 upright = cross(a.xyz,b.xyz);
    vec3 normal = upright;
    vec2 stepSize = normal.xy/vec2(20.0,19.8);
    if (rigChanged()) {
        normal = inLens(upright);
        stepSize = normal.xy/(vec2(64.0,44.0)*spread());
        a = vec4(inLens(a.xyz),a.w);
        b = vec4(inLens(b.xyz),b.w);
    }
    float pad = dot(abs(stepSize),vec2(0.501));
    float wide = length(normal);
    float support = max((a.w+0.003)*wide/max(0.001,a.z-a.w),(b.w+0.003)*wide/max(0.001,b.z-b.w));
    int id = index.x+1536*int(pixel.y);
    float z = min(a.z-a.w,b.z-b.w);
    if (bearing(id)) {
        float f = extent(id);
        z = min(z,b.z-f);
        float width = length(upright*vec3(1.0,0.56,1.0))*(f+0.003);
        support = max(support,width/max(0.001,b.z-f));
    }
    if (z<0.025) { return vec4(0.0,0.0,0.0,1.0); }
    return vec4(stepSize,normal.z,pad+support);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
