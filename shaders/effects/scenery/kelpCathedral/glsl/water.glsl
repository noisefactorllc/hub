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
uniform sampler2D crestTex;
uniform sampler2D cellTex;
uniform sampler2D coneTex;
in vec2 v_texCoord;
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

vec3 shotEye() {
    float t = phase();
    float yaw = (surge-0.5)*0.91+0.139*sin(t);
    float lift = 2.769+(altitude-0.5)*1.13+0.17*cos(t);
    return vec3(0.761*reefCenterX(shiftZ())+yaw,lift,0.0);
}
float diveZ(float z) {
    return z/sqrt(1.0+(z/24.0)*(z/24.0));
}

// Follow the winding channel. Keep unit travel near the authored camera
// and approach each bank, the rock floor and the surface continuously.
vec3 camera() {
    vec3 eye = shotEye();
    if (!rigChanged()) { return eye; }
    vec3 offset = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),5.0);
    eye.z = diveZ(offset.z);
    float bend = reefCenterX(shiftZ()+eye.z);
    eye.x += 0.761*(bend-reefCenterX(shiftZ()));
    float width = 1.62-sign(offset.x)*(eye.x-bend);
    float strafe = offset.x/width;
    eye.x += offset.x/sqrt(1.0+strafe*strafe);

    // The envelope bounds the bilinear reef in the channel, including
    // the near ray interval. Rise gently as the shingle banks steepen.
    float bank = abs(eye.x-bend);
    float low = 1.35+1.10*smoothstep(0.20,3.03,bank);
    eye.y += 1.03*smoothstep(0.90,3.13,bank);
    float room = eye.y-low;
    if (offset.y>0.0) { room = 7.67-eye.y; }
    float lift = offset.y/room;
    eye.y += offset.y/sqrt(1.0+lift*lift);
    return eye;
}
vec3 viewRay(vec2 uv) {
    vec3 eye = shotEye();
    float t = phase();
    vec2 q = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.21);
    if (rigChanged()) { q *= rigFov(); }
    float a = 0.041*cos(2.0*t+0.37);
    q = q*cos(a)+vec2(-q.y,q.x)*sin(a);
    vec3 aim = vec3(reefCenterX(shiftZ()+9.71),3.01+0.17*sin(t),11.71);
    vec3 dir = normalize(aim-eye);
    vec3 lateral = normalize(cross(vec3(0.0,1.0,0.0),dir));
    vec3 axis = normalize(dir*0.821+lateral*q.x+cross(dir,lateral)*q.y);
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
// A ray crosses a bilinear patch as a quadratic. Keep the entering
// root even when a ray starts in the opposite half of a saddle.
float entering(float a, float b, float c) {
    float det = b*b-4.0*a*c;
    if (det<0.0) { return 131.0; }
    float s = sqrt(det);
    if (b<0.0) { return 2.0*c/max(0.000000001,s-b); }
    if (a< -0.000000001) { return (-b-s)/(2.0*a); }
    return 131.0;
}
float relief(vec3 eye, vec3 ray, float start, float extent, bool ocean) {
    vec2 extentUV = vec2(336.0,504.0);
    float scale = 21.0;
    vec2 shift = vec2(167.5,0.5);
    float direction = 1.0;
    if (ocean) {
        extentUV = vec2(384.0,576.0);
        scale = 24.0;
        shift = vec2(0.5);
        direction = -1.0;
    }
    vec2 edges = step(vec2(0.0),ray.xz);
    vec2 velocity = scale*ray.xz;
    vec2 inv = vec2(1.0)/max(vec2(0.0000001),abs(velocity));
    vec2 home = eye.xz+vec2(0.0,shiftZ());
    float d = start;
    for (int i = 0; i<1264; i++) {
        if (d>extent) { break; }
        float y = eye.y+ray.y*d;
        vec2 uv = (home+d*ray.xz)*scale+shift;
        vec2 lo = mix(ceil(uv)-vec2(1.0),floor(uv),edges);
        ivec2 cell = ivec2(lo-extentUV*floor(lo/extentUV));
        vec2 toEdge = abs((floor(lo/8.0)+edges)*8.0-uv)*inv;
        float stepD = min(toEdge.x,toEdge.y);
        vec2 limits = texelFetch(coneTex,cell/8,0).xy;
        float margin = y-limits.x;
        if (ocean) { margin = limits.y-y; }
        if (margin+min(0.0,direction*ray.y)*stepD>0.0) {
            d += stepD+0.0000071;
            continue;
        }
        vec2 f = (home-(lo-shift)/scale+d*ray.xz)*scale;
        toEdge = abs(edges-f)*inv;
        stepD = min(toEdge.x,toEdge.y);
        vec4 h = vec4(0.0);
        if (ocean) {
            h = vec4(SURF_Y)+2.66666667*texelFetch(crestTex,cell,0);
        } else {
            h = texelFetch(cellTex,cell,0);
        }
        vec2 diff = h.yz-vec2(h.x);
        float twist = h.w-h.z-diff.x;
        float c = direction*(y-h.x-dot(diff,f)-twist*f.x*f.y);
        if (c<=0.0) { return d; }
        float b = direction*(ray.y-dot(diff,velocity)-twist*dot(f.yx,velocity));
        float a = -direction*twist*velocity.x*velocity.y;
        float hit = entering(a,b,c);
        if (hit>=0.0 && hit<=stepD && d+hit<=extent) { return d+hit; }
        d += stepD+0.0000071;
    }
    return 61.0;
}
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float sea = 61.0;
    float limit = min(0.101,max(0.00001,(8.59-eye.y)/54.0));
    if (ray.y>0.101 || (rigChanged() && ray.y>limit)) {
        sea = relief(eye,ray,max(0.0,(8.59-eye.y)/ray.y),min(54.0,(10.21-eye.y)/ray.y),true);
    }
    float stop = min(sea,23.9);
    if (ray.y>0.01) { stop = min(stop,(7.11-eye.y)/ray.y); }
    float reef = relief(eye,ray,0.17,stop,false);
    return vec4(reef,sea,0.0,1.0);
}

void main() { fragColor = draw(v_texCoord); }
