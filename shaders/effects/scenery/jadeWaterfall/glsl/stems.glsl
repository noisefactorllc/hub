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
uniform float cascades;
uniform float emerald;
uniform float sunbeams;
uniform float moss;
uniform float mist;
uniform float warmth;
uniform sampler2D landTex;
out vec4 fragColor;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;
const float BAY_Z = 6.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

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
float openArc() {
    if (!rigChanged()) { return 0.0; }
    float moveBy = length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(rigFov()-1.0));
}
float hashCell(ivec2 p) {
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
        mix(hashCell(ivec2(i)), hashCell(ivec2(i + vec2(1.0, 0.0))), u.x),
        mix(hashCell(ivec2(i + vec2(0.0, 1.0))), hashCell(ivec2(i + vec2(1.0, 1.0))), u.x),
        u.y
    );
}

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(ivec2(vec2(i.x, y0))), hashCell(ivec2(vec2(i.x + 1.0, y0))), u.x),
        mix(hashCell(ivec2(vec2(i.x, y1))), hashCell(ivec2(vec2(i.x + 1.0, y1))), u.x),
        u.y
    );
}

float fbm3Z(vec2 p, float repY) {
    float v = 0.0;
    float a = 0.52;
    vec2 q = p;
    float r = repY;
    for (int i = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

float fbm4Clean(vec2 st) {
    vec2 p = st;
    float s = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(p);
        p = vec2(0.80 * p.x - 0.60 * p.y, 0.60 * p.x + 0.80 * p.y) * 2.03 + vec2(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}

float gorgeCenterX(float pzLin) {
    float a = pzLin * (TAU / PERIOD_Z);
    return 0.381 * sin(a) - 0.147 * cos(2.0 * a + 0.5);
}

float bell(float x) { return exp(-x*x); }
float springZ(float id) { return 5.971+12.0*id; }
float springY(float id) { return 3.13+0.31*id; }
float springX(float id) { return -2.817+gorgeCenterX(springZ(id)); }
vec3 halfLight(vec3 delta) { return delta*inversesqrt(max(dot(delta,delta),0.00000001)); }
float season() { return fract(time)*TAU; }
float scroll() { return fract(travel)*PERIOD_Z; }
float period(float s) { return (fract(s/24.0+0.5)-0.5)*24.0; }

vec3 sun() { return normalize(vec3(-0.191,0.489,1.0)); }
vec3 camera() {
    float t = season();
    float swayX = (sat(drift)-0.5)*1.371+0.117*sin(t);
    return vec3(gorgeCenterX(scroll())+swayX,1.201+0.061*cos(2.0*t),0.0);
}
vec3 station() {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
}
vec3 gorgeAxis(vec3 v) {
    if (!moved) { return v; }
    return rigDirection(v,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec3 inFilm(vec3 v) {
    if (!moved) { return v; }
    vec3 q = viewMatrix[0].xyz*v.x+viewMatrix[1].xyz*v.y-viewMatrix[2].xyz*v.z;
    return vec3(q.xy,-q.z);
}

vec3 viewRay(vec2 coord) {
    vec3 eye = camera();
    vec2 uv = (coord-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.25);
    vec3 look = vec3(gorgeCenterX(scroll()+12.0)*0.73,2.31,12.0);
    vec3 forward = normalize(look-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),forward));
    vec3 up = cross(forward,right);
    if (moved) { uv *= rigFov(); }
    return gorgeAxis(normalize(forward*0.971+right*uv.x+up*uv.y));
}
vec4 chartSample(vec2 addr) {
    vec2 addr2 = vec2(clamp(addr.x,0.0,1182.999),addr.y);
    ivec2 p = ivec2(floor(addr2));
    p.y -= 576*int(floor((float(p.y)+0.5)/576.0));
    int nextRow = (p.y+1)%576;
    vec2 a = fract(addr2);
    vec4 x0 = mix(texelFetch(landTex,p,0),texelFetch(landTex,p+ivec2(1,0),0),a.x);
    vec4 x1 = mix(texelFetch(landTex,ivec2(p.x,nextRow),0),texelFetch(landTex,ivec2(p.x+1,nextRow),0),a.x);
    return mix(x0,x1,a.y);
}
// Project pinnate leaves from sockets on the same rock relief used
// for primary rays. Each fan bends in the current independently.
// All ferns of a reach stay in the same periodic window. Its back
// edge follows the valley heading and stays outside the visible grove.
float groveZ(float z) {
    float offset = 0.0;
    if (moved) {
        offset = station().z+9.0*(gorgeAxis(vec3(0.0,0.0,1.0)).z-1.0);
    }
    return offset+24.0*fract((z-scroll()+3.0-offset)/24.0)-3.0;
}
vec4 draw(vec2 pixel) {
    moved = rigChanged();
    viewShift = openArc();
    int k = int(pixel.x);
    int row = k/6;
    float side = 2.0*float(row%2)-1.0;
    float id = float(row);
    float r = hashCell(ivec2(vec2(id,37.0)));
    float z = (float((row/2)%16)+0.11+0.77*r)*1.5;
    float height = (float(row/32)+0.58+0.79*hashCell(ivec2(vec2(id,71.0))))*0.941;
    float origin = 312.0+248.0*step(0.0,side);
    float x = -side*chartSample(vec2(origin+24.0*height,z*24.0)).x;
    vec3 base = vec3(x,height,groveZ(z))-station();
    float amplitude = 0.341+0.437*hashCell(ivec2(vec2(id,55.0)))+0.319*smoothstep(2.77,4.63,height);
    float f = float(k%6);
    float theta = 2.411*id+2.497*f;
    float swing = 0.119*sin(season()*2.0+id+f*0.41);
    float extent = amplitude*(0.61+0.861*hashCell(ivec2(vec2(float(k),51.0))));
    vec3 axis = vec3(-side*(0.557+0.36*sin(theta)),-0.437+0.691*cos(f*4.1+id)+swing,0.79*cos(theta));
    if (height>4.37) { axis.y += 0.61; }
    if (f>4.5 && height>1.79) {
        axis = vec3(-side*(0.24+0.13*swing),-1.0,0.181*cos(theta)+swing);
        extent *= 1.37;
    }
    // Grow a fringe from the visible rim on the upstream chart.
    // Walk down to the last solid terrace so leaves stay rooted.
    if (row>=192 && row<224) {
        float index = float(row-192);
        x = -5.11+(index+0.37+0.53*r)*0.317;
        height = 9.37;
        for (int j = 0; j<55; j++) {
            z = -chartSample(vec2(984.0+24.0*x,16.0+24.0*height)).x;
            if (z<17.89) { break; }
            height -= 0.079;
        }
        base = vec3(x,height,z)-station();
        extent *= 0.691+0.317*r;
        axis = vec3(0.93*sin(theta),0.611+0.71*cos(f*3.91+id)+swing,-0.63-0.31*r);
        if (f>4.5) { axis = vec3(0.179*cos(theta)+swing,-1.0,-0.58); }
    }
    if (row>=224) {
        height = 5.821+0.931*(hashCell(ivec2(vec2(id,71.0)))-0.5);
        x = -side*chartSample(vec2(origin+24.0*height,z*24.0)).x;
        base = vec3(x,height,groveZ(z))-station();
        extent *= 1.37;
        axis = vec3(-side*(0.73+0.17*sin(theta)),0.371+0.79*cos(f*4.1+id)+swing,0.79*cos(theta));
        if (f>4.5) { axis.y -= 1.417; }
    }
    axis = normalize(axis)*extent;
    if (pixel.y>2.0) {
        vec3 lengthwise = axis/extent;
        vec3 lateral = normalize(cross(lengthwise,vec3(0.37,0.97,0.13)));
        vec3 arch = cross(lateral,lengthwise);
        float fold = 0.73+0.631*sin(float(k)*7.171);
        vec3 across = cos(fold)*lateral+sin(fold)*arch;
        return vec4(inFilm(across),1.0/extent);
    }
    float bound = 0.319*extent;
    return vec4(inFilm(base+axis*step(1.0,pixel.y)),bound);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
