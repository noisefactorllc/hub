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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float incline;
uniform float lift;
uniform sampler2D feedTex;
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

float turnTime() { return fract(time)*6.28318530718; }
float bell(float a) { return exp(-a*a); }
float sideOf(float x) { return 2.0*step(0.0,x)-1.0; }
float reciprocal(float x) { return sideOf(x)/max(0.00000001,abs(x)); }
vec3 inverseRay(vec3 d) {
    return (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.00000001));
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
    return vec3(2.717*(travel-0.5),2.719+0.93*(altitude-0.5),2.19*(approach-0.5));
}
vec3 camera() {
    vec3 origin = shotEye();
    if (!rigChanged()) { return origin; }
    vec3 shift = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),5.7);
    vec3 span = vec3(2.22,4.13,7.3)-origin;
    if (shift.x<0.0) { span.x = origin.x+2.22; }
    if (shift.y<0.0) { span.y = origin.y-1.45; }
    if (shift.z<0.0) { span.z = origin.z+9.3; }
    vec3 scaled = shift/span;
    return origin+shift/sqrt(vec3(1.0)+scaled*scaled);
}
vec3 sun() { return vec3(-0.213,1.0,0.171); }
vec2 projectSun(vec3 p) {
    return (p.xz-p.y*sun().xz-vec2(0.0,14.31))/12.0;
}
// Parcels rise from the impact zone and follow ballistic arcs.
// Fade at launch and re-entry, so wrapping a path is continuous.
vec4 draw(vec2 pixel) {
    int i = int(pixel.y);
    float id = floor(pixel.y);
    float a = hashCell(ivec2(vec2(id,3.0)));
    float b = hashCell(ivec2(vec2(id,17.0)));
    float c = hashCell(ivec2(vec2(id,29.0)));
    float d = hashCell(ivec2(vec2(id,53.0)));
    float phase = hashCell(ivec2(vec2(id,91.0)));
    int outlet = 1+int(step(0.69,b));
    float life = fract(fract(time)*(7.0+floor(9.0*c))+phase);
    float t = turnTime();
    float angle = 6.2831853*a+0.31*cos(t);
    vec2 axis = vec2(cos(angle),sin(angle));
    vec4 source = texelFetch(feedTex,ivec2(0,outlet),0);
    vec4 jet = texelFetch(feedTex,ivec2(1,outlet),0);
    vec2 impact = source.xz+jet.xy*sqrt(source.y-2.09);
    float burst = 0.71+0.29*cos(5.0*t+float(outlet));
    float height = 0.091+(2.11+1.19*burst)*sq(d);
    float run = 0.11+3.311*sq(d);
    vec2 loc = impact+axis*(0.019+run*life);
    float y = 2.091+4.0*height*life*(1.0-life);
    if (i>=720 && i<1200) {
        float plume = 0.37+1.17*sq(b);
        loc = vec2(0.0,14.31)+axis*(1.131+1.419*d+plume*life);
        y = 2.09+4.0*life*(1.0-life)*(0.17+1.71*sq(c));
    }
    if (i>=1200 && i<1600) {
        int feed = i%15;
        source = texelFetch(feedTex,ivec2(0,feed),0);
        float h = sq(life)*min(5.11,source.y-2.11);
        loc = source.xz+axis*(0.091+1.93*life*sq(b));
        y = source.y-h;
    }
    if (i>=1600) {
        loc = vec2(0.0,14.31)+axis*(2.91+2.211*b+0.417*sin(4.0*t+a));
        y = 1.931+7.917*life;
    }
    vec3 p = vec3(loc.x,y,loc.y)-camera();
    float radius = 0.00671+0.0137*sq(phase)+0.004*sq(d);
    float power = (0.29+1.41*c)*smoothstep(0.0,0.071,life)*(1.0-smoothstep(0.771,1.0,life));
    if (pixel.x<1.0) { return vec4(p,radius); }
    if (rigChanged()) {
        // Fold both hemispheres onto the unit disk. A spark subtends
        // a spherical cap. Its chord bounds either projected coordinate.
        float rangeP = length(p);
        float size = 4.41*(radius+0.00063*abs(rangeP-2.1-16.1*focus));
        vec2 center = p.xy/max(rangeP,0.00001);
        float chord = 2.0;
        if (size<rangeP) {
            float u = size/rangeP;
            chord = u*sqrt(2.0/(1.0+sqrt(max(0.0,1.0-u*u))))+0.00001;
        }
        vec2 halfGrid = vec2(27.0,21.0);
        vec2 lastTile = vec2(53.0,41.0);
        vec2 lo = clamp(floor((center+vec2(1.0-chord))*halfGrid),vec2(0.0),lastTile);
        vec2 hi = clamp(floor((center+vec2(1.0+chord))*halfGrid),vec2(0.0),lastTile);
        // Exact integer pairs in the existing float channels, tagged
        // above the range of the authored perspective coordinates.
        return vec4(vec2(4096.0)+64.0*lo+hi,power,0.29+0.71*d);
    }
    if (p.z<0.001) { return vec4(0.0); }
    return vec4((p.xy/p.z+vec2(0.87,0.41))*vec2(31.0,29.0),power,0.29+0.71*d);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
