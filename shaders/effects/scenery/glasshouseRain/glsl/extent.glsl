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
uniform float rain;
uniform float lanterns;
uniform float humidity;
uniform float motes;
uniform float focus;
uniform sampler2D gardenTex;
out vec4 fragColor;

const float BAY_Z = 3.2;
const float PERIOD_Z = 9.6;

float hashCell(ivec2 p) {
    uint h = (uint(p.x) * 1597334677u) ^ (uint(p.y) * 3812015801u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (vec2(3.0) - 2.0 * f);
    return mix(mix(hashCell(ivec2(i)), hashCell(ivec2(i + vec2(1.0, 0.0))), f.x),
               mix(hashCell(ivec2(i + vec2(0.0, 1.0))), hashCell(ivec2(i + vec2(1.0))), f.x), f.y);
}

float fbm4(vec2 q) {
    vec2 p = q;
    float a = 0.5;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
        v += a * noise2(p);
        p = vec2(1.63 * p.x - 1.25 * p.y, 1.25 * p.x + 1.63 * p.y) + vec2(8.31, 3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
vec2 turn(vec2 p, float a) { return p * cos(a) + vec2(-p.y, p.x) * sin(a); }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(ivec2(vec2(i.x, y0))), hashCell(ivec2(vec2(i.x + 1.0, y0))), f.x),
        mix(hashCell(ivec2(vec2(i.x, y1))), hashCell(ivec2(vec2(i.x + 1.0, y1))), f.x),
        f.y
    );
}

float fbm4Z(vec2 q, float repY) {
    float v = 0.0;
    v += 0.500 * noise2Z(q, repY);
    v += 0.250 * noise2Z(q * 2.0 + vec2(7.13, 3.0), repY * 2.0);
    v += 0.125 * noise2Z(q * 4.0 + vec2(15.41, 7.0), repY * 4.0);
    v += 0.0625 * noise2Z(q * 8.0 + vec2(29.83, 13.0), repY * 8.0);
    return v * 1.0666667;
}

const float TAU = 6.28318530718;
const float END_Z = 28.73;
float bell(float x) { return exp(-x*x); }

vec3 apseCrown(float side) {
    return vec3(2.311*side,2.89-0.31*side,END_Z+PERIOD_Z*fract(time)-1.61+0.28*side);
}

vec3 palmCrown(float side, float b) {
    float grove = hashCell(ivec2(vec2(311.0,b+19.0*side)));
    float high = sin(2.094395*b+1.32*side);
    return vec3(2.86+0.26*high,1.43-0.61*high,2.21+0.78*cos(2.094395*b+2.78*grove+side*1.76));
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

vec3 authoredEye(float t) {
    float stepBob = 0.028 * sin(4.0 * t);
    return vec3(0.48 * (travel - 0.5), 1.56 + 0.38 * (altitude - 0.5) + stepBob, 1.6 * (approach - 0.5) - 0.231 + 9.6 * fract(time));
}
vec3 aisleOffset() {
    return rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.8);
}

float vistaMotion() {
    if (!rigChanged()) { return 0.0; }
    float pan = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    return smoothstep(0.0,1.0,0.89*length(aisleOffset())+2.1*max(pan,roll)+abs(rigFov()-1.0));
}

// The walk follows the paved aisle between the planter walls. Ease
// into the gallery overhead and keep the eye inside the glass vault.
vec3 camera(float t) {
    vec3 eye = authoredEye(t);
    if (!rigChanged()) { return eye; }
    vec3 drift = aisleOffset();
    float x = drift.x/sqrt(1.0+drift.x*drift.x/0.9025);
    float down = min(0.0,drift.y);
    float up = max(0.0,drift.y);
    float span = max(0.0,abs(drift.z)-9.6);
    float z = sign(drift.z)*(min(abs(drift.z),9.6)+span/(1.0+span/4.4));
    float lift = up/sqrt(1.0+up*up/33.64)+down/(1.0-down/(eye.y-0.32));
    return eye+vec3(x,lift,z);
}

vec3 viewRay(vec2 uv, float t) {
    vec2 film = (uv - vec2(0.5)) * resolution / min(resolution.y, resolution.x * 1.24);
    if (rigChanged()) { film *= rigFov(); }
    vec2 yz = turn(vec2(film.y, 0.914), -(0.109 - 0.03 * (altitude - 0.5)));
    vec2 xz = turn(vec2(film.x, yz.y), -0.06 * (travel - 0.5));
    if (!rigChanged()) { return normalize(vec3(xz.x, yz.x, xz.y)); }
    return rigDirection(normalize(vec3(xz.x, yz.x, xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// Project the side of the aisle onto the camera and mirrored camera.
// Ratio space stays continuous at the front of the bed.
vec3 projectGarden(vec3 p, vec3 eye) {
    float x = max(0.001,abs(p.x-eye.x));
    float z = abs(p.z-eye.z);
    vec2 y = vec2(p.y-eye.y,p.y+eye.y);
    return vec3(z/(4.0*x+z),vec2(0.5)+0.5*y/(vec2(2.0*x)+abs(y)));
}
vec2 projectRay(vec3 ray) {
    float x = max(0.000001,abs(ray.x));
    return vec2(abs(ray.z)/(4.0*x+abs(ray.z)),0.5+0.5*ray.y/(2.0*x+abs(ray.y)));
}

// Bound the whole quadratic sheet by its Bezier control hull, including
// the transverse curl. Only rays in both projected intervals can hit it.
vec4 draw(vec2 px) {
    vec3 eye = camera(TAU*fract(time));
    int ix = int(px.x);
    int line = int(px.y)/3;
    int y = 4*line;
    vec4 root = texelFetch(gardenTex,ivec2(ix,y),0);
    vec4 axis = texelFetch(gardenTex,ivec2(ix,y+1),0);
    vec4 tangent = texelFetch(gardenTex,ivec2(ix,y+2),0);
    vec3 n = texelFetch(gardenTex,ivec2(ix,y+3),0).xyz;
    vec3 lo = vec3(1.0);
    vec3 hi = vec3(0.0);
    float bay = floor(authoredEye(TAU*fract(time)).z/BAY_Z)-11.0+float(line/2);
    vec2 sLo = vec2(1.0);
    vec2 sHi = vec2(0.0);
    float clearance = 6.0;
    float widest = 0.0;
    vec2 lower = vec2(100.0);
    vec2 upper = vec2(-100.0);
    float pad = 0.121*vistaMotion();
    for (int k = 0; k < 3; k++) {
        float u = float(k)*0.5;
        vec3 center = root.xyz+axis.xyz*(u*root.w)+n*(8.0*u*(1.0-u)*axis.w);
        for (int l = 0; l < 3; l++) {
            float s = float(l)-1.0;
            vec3 p = center+tangent.w*(s*tangent.xyz+0.147*(1.0-2.0*s*s)*n);
            clearance = min(clearance,(p.x-eye.x)*sign(root.x));
            widest = max(widest,abs(p.x-eye.x));
            vec2 spanZY = vec2(p.z-eye.z,p.y+eye.y);
            lower = min(lower,spanZY);
            upper = max(upper,spanZY);
            vec2 sky = vec2((abs(p.x)-0.24*p.y+0.6)/6.0,(p.z+0.13*p.y-bay*BAY_Z+3.2)/PERIOD_Z);
            sLo = min(sLo,sky);
            sHi = max(sHi,sky);
            vec3 f = projectGarden(p,eye);
            lo = min(lo,f);
            hi = max(hi,f);
        }
    }
    // The absolute-depth projection folds at the eye. Enclose that fold
    // and the range of reflected origins displaced by the wet paving.
    if (clearance <= 0.001+pad) {
        lo = vec3(0.0);
        hi = vec3(1.0);
    } else if (pad > 0.0) {
        float nearX = clearance-pad;
        float farX = widest+pad;
        float nearZ = max(0.0,max(lower.x,-upper.x)-pad);
        float farZ = max(upper.x,-lower.x)+pad;
        lo.x = min(lo.x,nearZ/(4.0*farX+nearZ));
        hi.x = max(hi.x,farZ/(4.0*nearX+farZ));
        float y0 = lower.y-pad;
        float y1 = upper.y+pad;
        float x0 = mix(nearX,farX,step(0.0,y0));
        float x1 = mix(farX,nearX,step(0.0,y1));
        lo.z = min(lo.z,0.5+0.5*y0/(2.0*x0+abs(y0)));
        hi.z = max(hi.z,0.5+0.5*y1/(2.0*x1+abs(y1)));
    }
    if (int(px.y)%3 == 2) { return vec4(sLo.x,sHi.x,sLo.y,sHi.y); }
    if (int(px.y)%3 == 0) { return vec4(lo.x,hi.x,lo.y,hi.y); }
    return vec4(lo.x,hi.x,lo.z,hi.z);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
