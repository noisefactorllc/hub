#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float surge;
uniform float altitude;
uniform float sunrays;
uniform float kelpGlow;
uniform float clarity;
uniform float school;
uniform float plankton;
uniform sampler2D cellTex;
out vec4 fragColor;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;
const float SURF_Y = 9.4;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }
float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}
float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    return mix(
        mix(hash21(ivec2(i)), hash21(ivec2(i + vec2(1.0, 0.0))), u.x),
        mix(hash21(ivec2(i + vec2(0.0, 1.0))), hash21(ivec2(i + vec2(1.0, 1.0))), u.x),
        u.y
    );
}

// Seamless integer-periodic Y noise
float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(ivec2(vec2(i.x, y0))), hash21(ivec2(vec2(i.x + 1.0, y0))), u.x),
        mix(hash21(ivec2(vec2(i.x, y1))), hash21(ivec2(vec2(i.x + 1.0, y1))), u.x),
        u.y
    );
}

float phase() { return TAU*fract(time); }
float shiftZ() { return PERIOD_Z*fract(travel); }
float reefCenterX(float z) {
    float a = z*0.2617993878;
    return 0.67*sin(a)-0.391*cos(2.0*a+0.5)+0.11*sin(3.0*a);
}
vec2 bedUV(vec2 p, float scroll) {
    return vec2(167.5,0.5)+21.0*(p+vec2(0.0,scroll));
}
ivec2 bedCell(vec2 lower) {
    vec2 extent = vec2(336.0,504.0);
    return ivec2(lower-extent*floor(lower/extent));
}
float evalReefHeight(vec2 p, float scroll) {
    vec2 q = bedUV(p,scroll);
    vec2 f = fract(q);
    vec4 s = texelFetch(cellTex,bedCell(floor(q)),0);
    return mix(mix(s.x,s.y,f.x),mix(s.z,s.w,f.x),f.y);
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

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

float diveZ(float z) {
    return z/sqrt(1.0+(z/24.0)*(z/24.0));
}

float rootDepth(float z) {
    if (!rigChanged()) { return wrapMod(z-shiftZ()+3.3,24.0)-3.3; }
    float eyeZ = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),5.0).z;
    eyeZ = diveZ(eyeZ);
    return wrapMod(z-shiftZ()-eyeZ+3.3,24.0)-3.3+eyeZ;
}

// Anchor the holdfasts in the same bilinear patch as the visible reef.
vec4 draw(vec2 pixel) {
    int id = int(pixel.x);
    float seed = float(id);
    float a = hash21(ivec2(vec2(seed,31.0)));
    float b = hash21(ivec2(vec2(seed,91.0)));
    float c = hash21(ivec2(vec2(seed,123.0)));
    float d = hash21(ivec2(vec2(seed,217.0)));
    if (pixel.y>3.0) { return vec4(a,b,c,d); }
    if (pixel.y>2.0) {
        float side = float(id%2)*2.0-1.0;
        float z = 1.5*float(id/6)+0.071+1.367*a;
        float r = float((id%6)/2);
        float x = reefCenterX(z)+(0.71+1.631*r+1.291*b)*side;
        float width = (0.41+0.66*c)*(0.54+0.461*smoothstep(1.17,2.59,abs(x-reefCenterX(z))));
        float y = evalReefHeight(vec2(x,z),0.0)-0.111*width;
        return vec4(x,y,rootDepth(z),width);
    }
    if (pixel.y>1.0) { return vec4(a,b,c,d); }
    float side = float(id%2)*2.0-1.0;
    float z = (float(id/4)+0.5)*2.4+1.411*(a-0.5)+0.67*float((id%4)/2);
    float r = 3.191+1.631*float((id%4)/2)+1.131*(b-0.5);
    float top = 7.99+1.179*c;
    if (id>=40) {
        z = (float((id-40)/2)+0.5)*3.0+1.711*(a-0.5);
        r = 1.91+1.13*b;
    }
    float x = reefCenterX(z)+r*side;
    float y = evalReefHeight(vec2(x,z),0.0)-0.091;
    if (id>=40) { top = y+1.131+0.921*c; }
    float dz = rootDepth(z);
    return vec4(x,y,dz,top);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
