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
uniform float lavender;
uniform float sunlight;
uniform float breeze;
uniform float haze;
uniform float warmth;
uniform sampler2D frustumTex;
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

float wave() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float cp(float q) { return 6.28318530718*fract(q/24.0); }
float tile(vec2 p, vec2 count) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    vec2 a = l-count*floor(l/count);
    vec2 b = a+vec2(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}

float ribbon(float z) {
    float a = cp(z);
    return 1.301*sin(a-0.719)+0.173*sin(2.0*a+0.811);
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

vec3 rail() {
    float t = wave();
    float z = fract(travel)*24.0;
    float x = ribbon(z)+0.473+2.791*(drift-0.5)+0.161*sin(2.0*t);
    float y = 1.577+0.976*(altitude-0.48)+0.119*cos(cp(z)*2.0)+0.073*sin(t);
    return vec3(x,y,z);
}

// The authored pitch and sway stay in the ray. Build the orbit frame
// from heading alone so a turn about world up keeps the horizon level.
vec3 shotAxis(vec3 a) {
    float t = wave();
    float tall = 1.0-smoothstep(0.62,1.51,resolution.x/resolution.y);
    vec2 xz = turn(a.xz,-0.126-0.151*tall+0.036*sin(t+0.691)+0.113*(drift-0.5));
    return vec3(xz.x,a.y,xz.y);
}

vec3 camera() {
    vec3 eye = rail();
    if (!rigChanged()) { return eye; }
    return rigOrigin(eye, shotAxis(vec3(1.0,0.0,0.0)), shotAxis(vec3(0.0,1.0,0.0)), shotAxis(vec3(0.0,0.0,1.0)), 3.2);
}

vec3 viewRay(vec2 uv) {
    float t = wave();
    float tall = 1.0-smoothstep(0.62,1.51,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.21*resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.0057*sin(t*2.0));
    vec2 yz = turn(vec2(p.y,1.046-0.179*tall),0.071+0.071*(altitude-0.48)+0.011*sin(t));
    vec2 xz = turn(vec2(p.x,yz.y),-0.126-0.151*tall+0.036*sin(t+0.691)+0.113*(drift-0.5));
    vec3 ray = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return ray; }
    return rigDirection(ray, shotAxis(vec3(1.0,0.0,0.0)), shotAxis(vec3(0.0,1.0,0.0)), shotAxis(vec3(0.0,0.0,1.0)));
}

vec3 mas() {
    float a = cp(rail().z);
    return vec3(6.37,1.285,15.81-1.413*sin(a));
}
// Slide both maps in whole columns, keeping every root and seed
// in world coordinates, including when travelling past the field.
float columnOffset() {
    if (!rigChanged()) { return 0.0; }
    float x = camera().x;
    return floor((x-clamp(x,-1.25,1.25))*32.0);
}
float anchor() {
    // The cache follows the view. Its origin moves by whole plant rows.
    float row = floor(camera().z*32.0);
    if (!rigChanged()) { return row; }
    float z = viewRay(vec2(0.5)).z;
    float share = sat(0.5-0.671*z/max(1.0,rigFov()));
    return row-2.0*floor(383.0*share);
}
// Survey a grid snapped to the planted rows. Only whole cells
// enter and leave at the far edge as the eye moves through the field.
vec4 draw(vec2 pixel) {
    vec3 eye = camera();
    vec2 p = (pixel-vec2(576.0-columnOffset(),-anchor()))/32.0;
    float x = p.x;
    float z = p.y-rail().z;
    // Allow for the root offset, lateral reach, filtering and the
    // neighbour used by the slope test on the edge of the bank.
    vec3 span = texelFetch(frustumTex,ivec2(0),0).xyz;
    vec2 range = eye.xx+max(p.y-eye.z,0.0)*span.xy;
    if (span.z<6.99 && (x<range.x-span.z || x>range.y+span.z)) { return vec4(-4.0,0.0,0.0,0.0); }
    float a = cp(p.y);
    vec3 house = mas();
    vec2 delta = vec2(x-house.x,z-house.z);
    float yard = 1.0-smoothstep(0.476,1.487,length(delta*vec2(0.179,0.431)));
    float flow = ribbon(p.y);
    float valley = 0.093*sin(x*0.737+a)+0.086*cos(a*2.0)+0.032*sin(3.0*a+x*0.951);
    float crest = smoothstep(4.0,17.31,z)*mix(-0.061,1.127,smoothstep(-3.87,5.37,x+sin(z*0.517)));
    float land = valley+crest-0.17*bell((z-10.0)*0.29)-0.179*bell((x+3.2)*0.46)*bell((z-9.7)*0.251);
    land += 1.117*smoothstep(10.0,18.0,z)*smoothstep(2.1,7.5,-x);
    land += smoothstep(9.6,15.1,x)*smoothstep(8.1,14.7,z)*(0.263*cos(x*0.911+0.461*z)-0.151);
    if (z<0.0) {
        float farBank = 0.61+0.45*sin(x*0.43+a)+0.21*cos(x*0.8-a*2.0);
        land += smoothstep(0.0,16.0,-z)*farBank;
    }
    // The far side of the crest falls away behind the farmhouse.
    land = mix(land,valley,smoothstep(23.93,26.73,z));
    land = mix(land,house.y,yard);
    float orchard = bell((x-house.x)*0.246)*bell((z-house.z+2.411)*0.671);
    land += 0.053*orchard;
    float noiseA = tile(p*vec2(4.1,5.0),vec2(512.0,120.0));
    float noiseB = tile(p*vec2(11.13,10.0),vec2(512.0,240.0));
    float seed = hashCell(ivec2(vec2(floor(pixel.x)+columnOffset(),floor(fract(p.y/24.0)*768.0))));
    float contour = x-flow-1.479*smoothstep(3.0,14.0,z)+0.146*sin(0.739*x+2.0*a)+0.087*sin(0.811*x-a);
    float lane = contour/1.077;
    float ravine = x+4.541+0.903*cos(2.0*a);
    float roadside = smoothstep(0.117,0.541,abs(ravine)+noiseA*0.15);
    if (ravine<0.0) { lane = p.y*1.375+0.37*sin(x*1.09)+0.616*x+0.29*sin(a); }
    float pulse = 0.019*breeze*sin(2.0*wave()+4.0*a+x*1.671);
    float flank = fract(lane)-0.5-0.037*(noiseA-0.5)-pulse;
    float swell = cos(6.2831853*(p.y*1.625+(21.0/33.0)*floor(lane)+0.163*noiseA));
    float crown = 1.0-sq(flank/(0.369+0.026*swell+noiseA*0.019));
    float shrub = sqrt(max(0.0,crown))*roadside*(1.0-yard);
    float gravel = 0.011*(noiseB-0.51)+0.008*(seed-0.5)+0.011*noiseA;
    float top = (0.293+0.133*lavender+0.027*swell+0.064*(noiseA-0.5)+0.041*(noiseB-0.5)+0.016*(seed-0.5))*shrub*(1.0-0.387*orchard);
    return vec4(land+max(gravel,top),shrub,flank,swell);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
