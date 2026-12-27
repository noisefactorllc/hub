#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float erosion;
uniform float vents;
uniform float current;
uniform float plumes;
uniform float sunlight;
uniform float focus;
uniform float snow;
uniform sampler2D fluxTex;
in vec2 v_texCoord;
out vec4 fragColor;

vec4 fluxLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(fluxTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(fluxTex,a,0),texelFetch(fluxTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(fluxTex,a+ivec2(0,1),0),texelFetch(fluxTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}


float sat(float a) { return clamp(a,0.0,1.0); }

vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float bell(float x) { return exp(-x*x); }
float tau() { return 6.28318530718*fract(time); }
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

float whaleView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = tau();
    float z = 3.091*approach-0.49;
    float x = 0.964*(travel-0.29)+0.137*sin(2.0*t)-0.101*z;
    return vec3(x,0.931+0.672*altitude+0.057*sin(3.0*t),z);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.8);
    eye = clamp(eye,vec3(-6.0,0.7,-10.0),vec3(6.0,8.0,22.0));
    // Keep a low lens outside the port-side chimney.
    float abeam = (1.0-smoothstep(1.61,3.17,abs(eye.z-10.05)))*(1.0-smoothstep(5.57,6.77,eye.y));
    eye.x = max(eye.x,-6.0+1.04*abeam);
    float axis = 3.931*cos(0.143*eye.z+0.271)-2.031;
    float slope = -0.024*eye.z+0.127*sin(1.237*eye.z);
    float bank = smoothstep(1.59,4.31,abs(eye.x-axis+0.111*eye.z));
    eye.y = mix(eye.y,max(eye.y,slope+0.541+0.741*bank),whaleView());
    return eye;
}
vec3 viewRay(vec2 uv) {
    float t = tau();
    float tall = 1.0-smoothstep(0.57,1.45,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.19);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.049*sin(t)-0.021*cos(2.0*t));
    vec2 yz = turn(vec2(p.y,0.938-0.194*tall),0.118+0.058*altitude-0.051*sin(t));
    vec2 xz = turn(vec2(p.x,yz.y),0.011+0.103*approach-0.069*sin(t));
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// A single direction in air defines both Snell's window and the
// underwater beam axis. The horizontal wave train repeats in world space.
vec3 airSun() { return normalize(vec3(0.142,0.747,1.0)); }
vec3 subSun() { return -refract(-airSun(),vec3(0.0,1.0,0.0),0.75); }
vec2 slopeSun() { return subSun().xz/subSun().y; }

float causticAt(vec2 p, float depth) {
    vec2 uv = (fract(p/vec2(6.0,9.0))*vec2(240.0,360.0)+vec2(1.0))/vec2(242.0,362.0);
    vec2 flux = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(1.29,3.227,depth));
}

vec4 raysRest(vec3 eye, vec3 ray) {
    if (ray.y< -0.248) { return vec4(0.0); }
    vec2 origin = (eye.xz+(9.504-eye.y)*slopeSun())/2.75;
    vec2 slope = (ray.xz-ray.y*slopeSun())/2.75;
    vec4 sum = vec4(0.0);
    for (int j = 0; j<18; j++) {
        float z = 3.18+0.321*float(j);
        float d = (z-origin.y)/max(0.0001,slope.y);
        if (d>33.0) { break; }
        if (d<=0.0) { continue; }
        vec2 q = origin+d*slope;
        float h = (9.504-eye.y-d*ray.y)/2.75;
        float pool = bell(1.061*(q.x-0.533))*bell(0.403*(q.y-6.31));
        float flux = causticAt(q,2.56);
        float veil = smoothstep(0.494,3.52,flux);
        float fog = smoothstep(1.58,7.58,d)*smoothstep(-0.097,0.241,h)*exp(-0.057*d-1.14*abs(h));
        vec3 v = smoothstep(vec3(4.0,8.0,15.0),vec3(7.0,13.0,22.0),vec3(d));
        sum += vec4(1.0-v.x,v.x-v.y,v.y-v.z,v.z)*pool*(0.151+veil)*fog*(1.0-smoothstep(27.0,33.0,d));
    }
    float hg = pow(sat(dot(ray,subSun())),3.0);
    return sum*(0.269+sunlight)*(0.391+hg)*smoothstep(-0.248,0.017,ray.y);
}

vec4 raysWorld(vec3 eye, vec3 ray) {
    float downFade = smoothstep(-0.78,0.02,ray.y);
    if (downFade <= 0.001) { return vec4(0.0); }
    vec3 sun = subSun();
    vec2 sSlope = slopeSun();
    vec4 sum = vec4(0.0);
    for (int j = 0; j<18; j++) {
        float d = 1.65+(float(j)+0.5)*1.714;
        vec3 pos = eye+d*ray;
        float h = (9.504-pos.y)/2.75;
        if (h < -0.10) { break; }
        vec2 q = pos.xz/2.75+h*sSlope;
        float heroPool = bell(1.061*(q.x-0.533))*bell(0.403*(q.y-6.31));
        float seaPatch = 0.22+0.14*(0.5+0.5*sin(q.x*0.41+0.73)*cos(q.y*0.33-0.51));
        float pool = max(heroPool,seaPatch);
        float flux = causticAt(q,clamp(h,0.4,3.4));
        float veil = smoothstep(0.494,3.52,flux);
        float fog = smoothstep(1.58,7.58,d)*smoothstep(-0.097,0.241,h)*exp(-0.057*d-1.05*max(0.0,h));
        vec3 v = smoothstep(vec3(4.0,8.0,15.0),vec3(7.0,13.0,22.0),vec3(d));
        sum += vec4(1.0-v.x,v.x-v.y,v.y-v.z,v.z)*pool*(0.151+veil)*fog*(1.0-smoothstep(27.0,33.0,d));
    }
    float mu = dot(ray,sun);
    float hg = pow(sat(mu),3.0);
    float phaseScale = mix(0.22,0.391,smoothstep(-0.85,0.0,mu))+hg;
    return sum*1.04*(0.269+sunlight)*phaseScale*downFade;
}

// Integrate each shaft into overlapping distance intervals. Keep sharp
// silhouettes for nearby bones by weighting those intervals at the hit.
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float view = whaleView();
    if (view <= 0.0) { return raysRest(eye,ray); }
    if (view >= 1.0) { return raysWorld(eye,ray); }
    return mix(raysRest(eye,ray),raysWorld(eye,ray),view);
}

void main() { fragColor = draw(v_texCoord); }
