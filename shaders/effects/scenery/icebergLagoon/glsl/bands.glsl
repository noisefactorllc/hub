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
uniform float icebergs;
uniform float glacierBlue;
uniform float ripples;
uniform float twilight;
uniform float warmth;
uniform sampler2D groupTex;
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


float swing() {
    if (!rigChanged()) { return 0.0; }
    // Resolve the quarter-turn through the dominant component. The
    // matrix can carry a signed zero exactly on the transverse axis.
    float x = -viewMatrix[0].z;
    float z = viewMatrix[2].z;
    if (abs(x)>abs(z)) { return sign(x)*(1.57079632679-atan(z/abs(x))); }
    if (abs(z)<0.000001) { return 0.0; }
    return atan(x,z);
}

float survey() {
    float pitch = abs(viewMatrix[1].z);
    // A frustum containing the pole needs all longitudes. Overscan
    // the wrap by a texel on either side for the filtered lookups.
    float lens = max(0.0,rigFov()-1.0);
    float pole = pitch+0.235*lens;
    return min(6.31,2.24+1.19*lens+4.07*smoothstep(0.31,0.84,pole));
}



float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float wrapMod(float x, float m) { return x-m*floor(x/m); }
float bell(float x) { return exp(-x*x); }
float phase() { return 6.28318530718*fract(time); }
vec3 rail() {
    float t = phase();
    return vec3(9.672+24.0*fract(travel)-0.713*sin(t),0.881+altitude*0.673+0.037*cos(2.0*t),0.07*sin(t));
}

// The authored pitch and sway stay in the ray. Build the orbit frame
// from heading alone so a turn about world up keeps the horizon level.
vec3 lagoonAxis(vec3 p) {
    vec2 xz = turn(p.xz,0.479-0.317*(drift-0.5));
    return vec3(xz.x,p.y,xz.y);
}

// The virtual eye in the water reflects this same translated origin.
vec3 camera() {
    if (!rigChanged()) { return rail(); }
    return rigOrigin(rail(),lagoonAxis(vec3(1.0,0.0,0.0)),lagoonAxis(vec3(0.0,1.0,0.0)),lagoonAxis(vec3(0.0,0.0,1.0)),0.961);
}


// Conservative projected bounds. The mirror eye has the same XZ origin.
vec4 draw(vec2 pixel) {
    vec3 eye = camera();
    float az = (pixel.x/1536.0-0.5)*survey()-0.479+swing();
    uint large = 0u;
    uint small = 0u;
    // Secondary rays leave any point on the swash. Bin their origins
    // independently of the eye, splitting left and right travel.
    float row = floor(pixel.x/128.0);
    float startX = (pixel.x-128.0*row)*0.1875;
    float startZ = row*0.375;
    uint leftBits = 0u;
    uint rightBits = 0u;
    float slope = tan(az);
    float span = max(abs(tan(az+0.000335*survey())-slope),abs(tan(az-0.000335*survey())-slope));
    for (int k = 0; k<45; k++) {
        vec3 pos = texelFetch(groupTex,ivec2(0,k),0).xyz;
        vec3 box = texelFetch(groupTex,ivec2(1,k),0).xyz;
        float dz = pos.z-eye.z;
        float x = wrapMod(eye.x+slope*dz-pos.x+12.0,24.0)-12.0;
        float allowance = box.x+abs(slope)*box.z+(abs(dz)+box.z)*span;
        // Only select clusters in front of this bearing. At a transverse
        // lane the samples can straddle the pole and need both signs.
        if ((abs(x)<=allowance+0.002 && dz*sign(cos(az))+box.z>=-0.002) || abs(cos(az))<0.064) {
            if (k<21) { large |= 1u<<uint(k); }
            else { small |= 1u<<uint(k-21); }
        }
        if (k>=21 && pos.z+box.z>=startZ-0.002 && pos.z-box.z<=startZ+3.377) {
            float rel = startX-pos.x;
            float reach = box.x+1.597;
            if (abs(wrapMod(rel+10.5,24.0)-12.0)<=reach) { leftBits |= 1u<<uint(k-21); }
            if (abs(wrapMod(rel+13.5,24.0)-12.0)<=reach) { rightBits |= 1u<<uint(k-21); }
        }
    }
    return vec4(float(large),float(small),float(leftBits),float(rightBits));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
