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
uniform float sunrise;
uniform float eruption;
uniform float wind;
uniform float steam;
uniform float frost;
uniform float clarity;
uniform float ripples;
uniform float flurries;
uniform float focus;
uniform sampler2D worldTex;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

ivec2 cellIndex(vec2 p) {
    return ivec2(int(p.x),int(p.y));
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
    return mix(mix(hashCell(cellIndex(i)),hashCell(cellIndex(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(cellIndex(i+vec2(0.0,1.0))),hashCell(cellIndex(i+vec2(1.0))),f.x),f.y);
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

vec3 expose(vec3 c) {
    vec3 light = max(c,vec3(0.0));
    float peak = max(light.r,max(light.g,light.b));
    float y = dot(light,vec3(0.24,0.68,0.08));
    float hot = smoothstep(1.2,6.0,y);
    vec3 x = mix(light,vec3(y),0.26*hot);
    vec3 film = x*(x+vec3(0.046))/(x*(x+vec3(0.25))+vec3(0.32));
    vec3 colorGain = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    return sqrt(mix(film,colorGain,0.22-0.17*hot));
}


float tau() { return 6.28318530718*fract(time); }
float bell(float a) { return exp(-a*a); }
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

float rigDivide(float d) {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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

vec3 authoredEye() {
    float t = tau();
    return vec3(3.16*(travel-0.5)+0.34*sin(2.0*t),1.285+0.721*altitude,1.49*(approach-0.5)+0.066);
}
vec3 vistaShift() {
    return rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),9.0);
}

float vistaMotion() {
    if (!rigChanged()) { return 0.0; }
    float yaw = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    return smoothstep(0.0,1.0,0.5*length(vistaShift())+1.93*max(yaw,roll)+abs(rigFov()-1.0));
}

// Keep the central orbit at the authored focal distance, then ease
// the flight into the far terraces before reaching the edge of the map.
vec3 flight() {
    vec3 anchor = authoredEye();
    vec3 drift = vistaShift();
    float span = length(drift.xz);
    float tail = max(0.0,span-18.0);
    float rangeEnd = 23.0+12.0*smoothstep(0.71,0.986,drift.z/max(0.001,span));
    float reach = span-tail+tail/(1.0+tail/(rangeEnd-18.0));
    vec2 shift = drift.xz*(reach/max(0.000001,span));
    float up = max(0.0,drift.y);
    float down = min(0.0,drift.y);
    float y = anchor.y+up/sqrt(1.0+up*up/585.0)+down/(1.0-down/(anchor.y-0.62));
    return vec3(anchor.x+shift.x,y,anchor.z+shift.y);
}

vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    return flight();
}

vec3 viewRay(vec2 uv) {
    float t = tau();
    float tall = 1.0-smoothstep(0.67,1.56,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.36);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.023*sin(t)-0.008*sin(t*3.0));
    vec2 yz = turn(vec2(p.y,0.974-0.19*tall),0.097+0.113*altitude+0.021*cos(2.0*t));
    vec2 xz = turn(vec2(p.x,yz.y),0.193*(travel-0.5)+0.044*sin(t)-0.261*tall);
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}


// World-aligned sheets, each with its own wind phase and focus distance.
vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    for (int k = 0; k < 7; k++) {
        float z = float(k)*2.45+1.5;
        float dist = (z-eye.z)/rigDivide(ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        float span = 0.781+0.044*z;
        vec2 flow = (p-(vec2(0.39*sin(t+z),0.441*cos(t+z))))/span+vec2(z*17.0);
        vec2 cell = floor(flow);
        float id = hashCell(cellIndex(cell));
        vec2 shift = vec2(id,hashCell(cellIndex(cell+vec2(3.0,27.0))));
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.53;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float blur = 0.000471*abs(dist-6.0*focus-1.2);
        float rad = (0.0027+0.004*id+blur+dist*0.00074)/span;
        float r = dot(delta,delta)/sq(rad);
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3(0.477,0.391,0.611)*(exp(-r)+0.058*exp(-0.14*r))*(1.0-smoothstep(0.092,0.148,length(delta)))*fade*shine/(1.0+blur*82.0);
    }
    light *= 1.0-vistaMotion();
    return light*flurries;
}


// Opposing depth slopes cancel on a flat facade and accumulate in
// reveals, under tiled eaves and where pottery meets stone.
float obscurance(vec2 uv, float depth) {
    if (depth > 63.0) { return 1.0; }
    float sum = 0.0;
    float r = clamp(0.148*min(resolution.x*1.32,resolution.y)/max(0.21,depth),2.0,22.0);
    vec2 spoke = vec2(0.942,0.335);
    ivec2 hi = ivec2(textureSize(worldTex,0))-ivec2(1);
    ivec2 origin = ivec2(uv*resolution);
    for (int j = 0; j < 8; j++) {
        float pixels = 1.0+r*(0.089+0.11*float(j));
        vec2 span = floor(spoke*pixels+vec2(0.5));
        float a = texelFetch(worldTex,clamp(origin-ivec2(span),ivec2(0),hi),0).a;
        float b = texelFetch(worldTex,clamp(origin+ivec2(span),ivec2(0),hi),0).a;
        vec2 delta = vec2(depth)-vec2(a,b);
        float len = depth*length(span)/min(resolution.x*1.32,resolution.y);
        vec2 slope = delta*inversesqrt(delta*delta+vec2(1.31*len*len+0.000003));
        vec2 weight = vec2(1.0)-smoothstep(vec2(0.097),vec2(0.49),abs(delta));
        float factor = slope.x*weight.x+slope.y*weight.y;
        sum += clamp(factor-0.11,0.0,1.71);
        spoke = vec2(0.36236*spoke.x-0.93204*spoke.y,0.93204*spoke.x+0.36236*spoke.y);
    }
    return exp(-sum*0.139);
}
vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec3 radiance = sampleColor.rgb*obscurance(uv,sampleColor.a)+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(time));
    float grain = (hashCell(cellIndex(vec2(pixel)))-0.5)*0.007;
    return vec4(clamp(expose(radiance)+vec3(grain),vec3(0.0),vec3(1.0)),1.0);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() { fragColor = nmCompositeAlpha(draw(v_texCoord)); }
