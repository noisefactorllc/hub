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
uniform float curl;
uniform float pulse;
uniform sampler2D worldTex;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

vec4 worldLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(worldTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(worldTex,a,0),texelFetch(worldTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(worldTex,a+ivec2(0,1),0),texelFetch(worldTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}


float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

vec3 expose(vec3 c) {
    vec3 light = max(c,vec3(0.0));
    float peak = max(light.r,max(light.g,light.b));
    float y = dot(light,vec3(0.24,0.68,0.08));
    float hot = smoothstep(1.2,6.0,y);
    vec3 x = mix(light,vec3(y),0.157*hot);
    vec3 film = x*(x+vec3(0.046))/(x*(x+vec3(0.25))+vec3(0.32));
    vec3 colorGain = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    vec3 rgb = sqrt(mix(film,colorGain,0.22-0.17*hot));
    vec3 bright = max(vec3(0.0),rgb-vec3(0.871));
    return min(rgb,vec3(0.871))+bright/(vec3(1.0)+bright*3.81);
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

mat3 vaultAxes() {
    float t = 6.28318530718*fract(time);
    float pitch = -0.117+0.037*(approach-0.5);
    float yaw = 0.121+0.081*sin(t+0.352);
    float roll = 0.021*cos(2.0*t+0.21);
    vec3 forward = vec3(-sin(yaw)*cos(pitch),-sin(pitch),cos(yaw)*cos(pitch));
    vec3 right = vec3(cos(yaw),0.0,sin(yaw));
    vec3 up = cross(forward,right);
    return mat3(cos(roll)*right+sin(roll)*up,cos(roll)*up-sin(roll)*right,forward);
}

vec3 camera() {
    float t = 6.28318530718*fract(time);
    vec3 eye = vec3(0.721*(travel-0.5)+0.13*cos(t),0.626+0.610*altitude+0.097*sin(2.0*t),1.71*(approach-0.5));
    if (rigChanged()) {
        mat3 axes = vaultAxes();
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],1.85);
    }
    return eye;
}
vec3 viewRay(vec2 uv) {
    float t = 6.28318530718*fract(time);
    vec2 film = (uv-vec2(0.5))*resolution/max(0.643*resolution.y,min(resolution.y,resolution.x*1.24));
    if (rigChanged()) {
        mat3 axes = vaultAxes();
        vec3 rawRay = axes*vec3(film*rigFov(),0.939);
        return normalize(rigDirection(rawRay,axes[0],axes[1],axes[2]));
    }
    film = turn(film,0.021*cos(2.0*t+0.21));
    vec2 yz = turn(vec2(film.y,0.939),-0.117+0.037*(approach-0.5));
    vec2 xz = turn(vec2(film.x,yz.y),0.121+0.081*sin(t+0.352));
    return normalize(vec3(xz.x,yz.x,xz.y));
}
// World-aligned sheets, each with its own wind phase and focus distance.
bool inVault(vec3 p) {
    float axis = 0.269*p.z-0.86*sin(0.386*p.z)-0.387*cos(0.877*p.z-0.47)-0.162;
    return p.y>0.0 && length(vec2(p.x-axis,1.367*(p.y-1.39)))<7.9;
}

vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    for (int k = 0; k < 7; k++) {
        float z = float(k)*2.45+1.5;
        if (abs(ray.z)<0.001) { break; }
        if (ray.z<0.0) { z = 0.55-z; }
        float dist = (z-eye.z)/ray.z;
        if (dist <= 0.25 || dist >= depth) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        if (rigChanged() && !inVault(vec3(p,z))) { continue; }
        float span = 0.56+0.04*abs(z);
        vec2 flow = (p-(vec2(1.3*sin(t+z),0.56*cos(t*2.0+z))))/span+vec2(z*17.0);
        vec2 cell = floor(flow);
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.65;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float blur = 0.0024*abs(dist-6.0*focus-1.2);
        float rad = (0.0027+0.004*id+blur+dist*0.00074)/span;
        float r = dot(delta,delta)/sq(rad);
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3(1.99333,2.3,0.16235)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*motes;
}

vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    if (sampleColor.a<0.0) { return vec4(0.003,0.012,0.014,1.0); }
    vec3 recovered = worldLinear(uv).rgb;
    vec3 radiance = recovered+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(time));
    vec3 halo = vec3(0.0);
    ivec2 hi = ivec2(textureSize(worldTex,0))-ivec2(1);
    for (int i = 0; i < 8; i++) {
        float a = float(i)*2.39996;
        vec2 delta = vec2(cos(a),sin(a))*(0.96+0.14*float(i*i))*resolution.y/720.0*vec2(textureSize(worldTex,0))/max(resolution,vec2(1.0));
        vec3 spill = texelFetch(worldTex,clamp(pixel+ivec2(round(delta)),ivec2(0),hi),0).rgb;
        halo += max(spill-vec3(0.329),vec3(0.0));
    }
    radiance += halo*0.035;
    float grain = (hashCell(ivec2(vec2(pixel)))-0.5)*0.007;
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
