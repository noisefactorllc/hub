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
uniform float sag;
uniform float sunrise;
uniform float overgrowth;
uniform float haze;
uniform float enamel;
uniform float swing;
uniform sampler2D peakTex;
out vec4 fragColor;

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

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}
float wrap(float v, float per) { return per*fract(v/per+0.5)-0.5*per; }
float bell(float v) { return exp(-v*v); }
float taper(float y) { return 0.0171*(y+13.0); }
float bedJoint(float layer) {
    return max(0.0,0.107-0.671*abs(fract(layer)-0.5));
}
float bedding(vec3 p) { return 0.431*p.y+0.079*p.x; }
float cycle() { return 6.28318530718*fract(time); }
float lineHeight(float z) {
    float x = wrap(z-10.0,48.0)/24.0;
    return (x*x-1.0)*(1.171+0.511*sag);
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

vec3 shotEye() {
    float z = 48.0*fract(travel);
    float t = cycle();
    return vec3(-2.137+0.111*sin(3.0*t)+0.191*(approach-0.5),lineHeight(z)-3.041+(altitude-0.5)*1.1,z);
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 place = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),5.0);
    place.z = 48.0*fract(place.z/48.0);
    return place;
}
vec3 viewRay(vec2 uv) {
    float t = cycle();
    float tall = 1.0-smoothstep(0.69,1.59,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.157*resolution.x);
    p = turn(p,0.023*sin(3.0*t+0.431)+0.009*cos(t));
    vec2 yz = turn(vec2(p.y,1.073-0.307*tall),0.103+0.031*sin(2.0*t+0.171)+0.031*tall);
    vec2 xz = turn(vec2(p.x,yz.y),-0.057-0.121*(approach-0.5)-0.071*tall);
    return normalize(vec3(xz.x,yz.x,xz.y));
}
vec3 sun() { return normalize(vec3(-0.311,0.049+0.043*sunrise,1.0)); }
// An angular bin covers a bundle of camera rays. Visit all coarse
// tiles touched by the bundle, keeping the earliest possible contact.
// Tile boundaries lie on texel centres, including across the valley seam.
vec4 draw(vec2 pixel) {
    vec3 eye = camera();
    // March bundles along the dominant signed horizontal axis. On a
    // cross-valley view the repeating Z coordinate is the lateral axis.
    bool across = abs(viewMatrix[0].z)>abs(viewMatrix[2].z);
    float heading = viewMatrix[2].z;
    if (across) {
        eye = eye.zyx;
        heading = -viewMatrix[0].z;
    }
    vec2 lo = floor(pixel)/64.0-vec2(1.75,1.25);
    vec2 hi = lo+vec2(0.015625);
    float base = floor((eye.z-0.046875)/3.0);
    for (int j = 0; j<31; j++) {
        float row = base+float(j);
        float a = row*3.0+0.046875-eye.z;
        if (heading<0.0) {
            row = base-float(j);
            a = eye.z-(row*3.0+3.046875);
        }
        float b = min(88.0,a+3.0);
        if (a>88.0) { break; }
        a = max(a,0.0);
        float minY = eye.y+min(lo.y*a,lo.y*b)-0.001;
        float x0 = eye.x+min(lo.x*a,lo.x*b);
        float x1 = eye.x+max(hi.x*a,hi.x*b);
        int first = int(floor((x0+47.952125)/3.0));
        int last = int(floor((x1+47.954125)/3.0));
        // The envelope widens by less than one tile over the entire view.
        for (int i = 0; i<4; i++) {
            int k = first+i;
            if (k>last) { break; }
            ivec2 tile = ivec2(k,int(row)&15);
            if (across) { tile = ivec2(int(row)+16,k&15); }
            if (tile.x<0 || tile.x>31) { continue; }
            vec2 peak = texelFetch(peakTex,tile,0).xy;
            if (minY<=peak.y && taper(minY)<=peak.x) { return vec4(max(a-0.001,0.0)); }
        }
    }
    return vec4(117.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
