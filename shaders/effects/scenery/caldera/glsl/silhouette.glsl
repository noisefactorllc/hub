#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float eruption;
uniform float wind;
uniform float charge;
uniform float river;
uniform float shimmer;
uniform float embers;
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

float openArc() {
    if (!rigChanged()) { return 0.0; }
    float moveBy = length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(rigFov()-1.0));
}
vec3 rimEye() {
    float phase = 6.28318530718*fract(time);
    return vec3(0.178*(travel-0.5)+0.026*sin(phase),0.244+0.057*(altitude-0.5),0.147*(approach-0.5));
}
vec3 station() {
    if (!rigChanged()) { return rimEye(); }
    return rigOrigin(rimEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.0);
}
// One depth coordinate serves both the vent plane and the full panorama.
float depthAxis(vec3 d,float turn) {
    return mix(max(0.0001,d.z),max(0.00001,length(d.xz)),turn);
}
float distanceScale(vec3 eye) {
    return 1.0+max(0.0,eye.y-0.4)*2.5;
}
vec3 horizonGrid(float turn) {
    vec3 baseEye = rimEye();
    float k = mix(1.0/(1.0-baseEye.z),0.001,turn);
    float spread = mix(1.0,3.14159265359/atan(703.5*k/493.0,1.0),turn);
    return vec3(baseEye.x*(1.0-turn),k,spread);
}
vec2 radialRay(float x,float turn) {
    vec3 chart = horizonGrid(turn);
    float phi = atan((x-chart.x)*chart.y,1.0)*chart.z;
    return vec2(sin(phi),cos(phi));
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
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 p) {
    vec2 q = p;
    float a = 0.52;
    float h = 0.0;
    for (int i = 0; i<5; i++) {
        h += a*noise2(q);
        q = vec2(1.72*q.x-1.13*q.y,1.13*q.x+1.72*q.y)+vec2(3.75);
        a *= 0.5;
    }
    return h;
}

float sat(float a) {
    return clamp(a,0.0,1.0);
}

float sq(float x) {
    return x*x;
}

vec2 unit(float a) {
    return vec2(cos(a),sin(a));
}

float ink(float d, float aa) {
    return 1.0-smoothstep(-aa,aa,d);
}

float glow(float r, float s) {
    return 1.0/(1.0+sq(r/s));
}


vec4 draw(vec2 pixel) {
    float x = (pixel.x-704.0)/493.0;
    float turn = openArc();
    if (turn>0.0) {
        vec2 axis = radialRay(x,turn);
        x = mix(x,atan(axis.x,axis.y),turn);
    }
    float k = floor(pixel.y);
    vec2 w = vec2((x-0.121*(travel-0.5))*(3.7+0.917*k)+0.079*travel*k,17.34*k);
    float jag = fbm(w);
    float peak = 0.116+0.071*jag-0.033*k+0.013*fbm(w*7.11);
    if (abs(x)>2.87) {
        vec2 other = w-vec2(sign(x)*6.28318530718*(3.7+0.917*k),0.0);
        float grain = fbm(other);
        float join = 0.5*smoothstep(2.87,3.14159265,abs(x));
        peak = mix(peak,0.116+0.071*grain-0.033*k+0.013*fbm(other*7.11),join);
        jag = mix(jag,grain,join);
    }
    return vec4(peak,jag,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
