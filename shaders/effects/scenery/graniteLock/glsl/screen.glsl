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
uniform float fill;
uniform float pressure;
uniform float lamps;
uniform float weather;
uniform float focus;
uniform float motes;
uniform sampler2D poseTex;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float tide() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float level() { return -0.291+0.761*fill+0.037*sin(2.0*tide()); }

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

vec3 rigFrame(vec3 p) {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3(1.0,1.0,-1.0);
}

vec3 authoredEye() {
    float t = tide();
    return vec3(-2.465+0.876*(travel-0.5)+0.171*cos(t),1.916+0.487*(altitude-0.5),0.43+1.549*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    vec3 p = rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),7.0);
    // Follow the channel at water level, lifting over the steps, gates and parapets.
    if (abs(p.x)>16.0) { p.x = sign(p.x)*(16.0+23.0*(1.0-exp(-(abs(p.x)-16.0)/23.0))); }
    float along = p.z-6.0;
    if (abs(along)>18.0) { p.z = 6.0+sign(along)*(18.0+15.0*(1.0-exp(-(abs(along)-18.0)/15.0))); }
    float bank = smoothstep(2.88,4.08,abs(p.x));
    float quay = (1.0-smoothstep(-2.06,-1.47,p.x))*smoothstep(-12.5,-10.5,p.z)*(1.0-smoothstep(8.1,10.2,p.z));
    float corridor = smoothstep(-5.1,-2.95,p.z)*(1.0-smoothstep(13.8,17.1,p.z));
    float crest = smoothstep(2.97,3.91,abs(p.x))*corridor;
    float sill = 1.0-smoothstep(2.4,5.4,abs(p.z-12.0));
    float landing = 1.0-smoothstep(2.1,4.9,abs(p.z+12.0));
    float floorY = max(level()+0.57,(1.41+0.73*smoothstep(3.91,9.27,p.z))*quay);
    floorY = max(floorY,bank*(3.09+3.91*smoothstep(4.13,7.22,abs(p.x))));
    floorY = max(floorY,max(6.34*crest,6.23*sill));
    floorY = max(floorY,3.38*landing);
    float grove = (1.0-smoothstep(3.6,7.9,abs(p.z-12.0)))*smoothstep(3.3,5.7,abs(p.x));
    floorY = max(floorY,8.96*grove);
    p.y = max(p.y,floorY);
    return p;
}

vec3 viewRay(vec2 uv) {
    float narrow = 1.0-smoothstep(0.69,1.31,resolution.x/resolution.y);
    vec2 screen = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.271);
    if (rigChanged()) { screen *= rigFov(); }
    vec2 yz = turn(vec2(screen.y,1.024-0.031*narrow),-0.004+0.031*sin(tide()));
    vec2 xz = turn(vec2(screen.x,yz.y),-0.216-0.059*narrow+0.091*(travel-0.5));
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,max(0.01,xz.y))); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// Classify primary rays by horizontal and vertical projective angle.
// Testing against each wedge plane works across the near plane too.
vec4 draw(vec2 pixel) {
    int row = int(pixel.y);
    int axis = row/2;
    float left = floor(pixel.x)/384.0-1.0;
    float right = left+1.0/384.0;
    float a = 1.0-abs(left);
    float b = 1.0-abs(right);
    vec4 lanes = vec4(0.0);
    vec3 eye = camera();
    for (int j = 0; j < 3; j++) {
        uint word = 0u;
        for (int k = 0; k < 21; k++) {
            int i = (row%2)*63+j*21+k;
            vec3 p = texelFetch(poseTex,ivec2(0,i),0).xyz-eye;
            vec4 u = texelFetch(poseTex,ivec2(1,i),0);
            vec4 v = texelFetch(poseTex,ivec2(2,i),0);
            vec4 w = texelFetch(poseTex,ivec2(3,i),0);
            p = rigFrame(p);
            u = vec4(rigFrame(u.xyz),u.w);
            v = vec4(rigFrame(v.xyz),v.w);
            w = vec4(rigFrame(w.xyz),w.w);
            float high = p[axis]*a-p.z*left+abs(u[axis]*a-u.z*left)*u.w+abs(v[axis]*a-v.z*left)*v.w+abs(w[axis]*a-w.z*left)*w.w;
            float low = p[axis]*b-p.z*right-abs(u[axis]*b-u.z*right)*u.w-abs(v[axis]*b-v.z*right)*v.w-abs(w[axis]*b-w.z*right)*w.w;
            if (high >= -0.0001 && low <= 0.0001) { word = word | (1u<<uint(k)); }
        }
        lanes[j] = float(word);
    }
    return lanes;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
