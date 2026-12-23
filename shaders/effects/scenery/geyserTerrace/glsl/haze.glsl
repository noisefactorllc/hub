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
uniform float steam;
uniform float minerals;
uniform float turquoise;
uniform float sunlight;
uniform float warmth;
uniform sampler2D landTex;
uniform sampler2D mistTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;
const float TIER_SCALE = 3.08;
float wrapMod(float x, float m) { return x-m*floor(x/m); }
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

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hash21(ivec2(i)),hash21(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hash21(ivec2(i+vec2(0.0,1.0))),hash21(ivec2(i+vec2(1.0))),f.x),f.y);
}

float sat(float x) { return clamp(x,0.0,1.0); }
float sq(float x) { return x*x; }
float bell(float x) { return exp(-x*x); }

vec3 camera() {
    float t = TAU*fract(time);
    float x = 0.62+(drift-0.5)*2.37+0.163*sin(t*2.0);
    float y = 2.164+1.31*altitude+0.171*cos(3.0*t);
    return vec3(x,y,fract(travel)*PERIOD_Z);
}
vec3 viewRay(vec2 uv) {
    float t = TAU*fract(time);
    vec2 f = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.34);
    float pan = (drift-0.5)*0.26-0.021+0.019*sin(2.0*t);
    float lift = -0.205+0.071*(altitude-0.5)+0.011*cos(t);
    vec3 aim = normalize(vec3(pan,lift,1.0));
    vec3 u = normalize(cross(vec3(0.0,1.0,0.0),aim));
    return normalize(0.923*aim+u*f.x+cross(aim,u)*f.y);
}
// The program view turns about a level frame at the heading of the shot.
// The tilt of the shot belongs to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station() {
    vec3 eye = camera();
    if (rigChanged()) {
        mat3 axes = level(viewRay(vec2(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],6.0);
    }
    return eye;
}
vec3 gaze(vec2 uv) {
    if (!rigChanged()) { return viewRay(uv); }
    mat3 axes = level(viewRay(vec2(0.5)));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)),axes[0],axes[1],axes[2]);
}

vec3 dawn() { return normalize(vec3(-0.418,0.354,1.0)); }

vec2 vapor(vec3 p) {
    vec3 q = (p-vec3(-12.8,0.0,0.0))/vec3(0.2,0.135,0.375);
    if (q.x <= 0.0 || q.x >= 127.0 || q.y <= 0.0 || q.y >= 47.0) { return vec2(0.0); }
    int z = int(floor(wrapMod(q.z,64.0)));
    ivec2 base = ivec2(q.xy)+ivec2(128*(z%8),48*(z/8));
    vec3 f = fract(q);
    vec4 a = mix(texelFetch(mistTex,base,0),texelFetch(mistTex,base+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(mistTex,base+ivec2(0,1),0),texelFetch(mistTex,base+ivec2(1,1),0),f.x);
    vec4 c = mix(a,b,f.y);
    return mix(c.xy,c.zw,f.z);
}

vec4 applySteamPlumes(vec3 eye, vec3 ray, float depth, float t, vec3 sunDir, float jitter) {
    if ((ray.y > 0.32 && !rigChanged()) || depth < 2.11) { return vec4(0.0,0.0,0.0,1.0); }
    // A ray from above meets the steam at its top.
    float entry = 0.0;
    float veil = 0.0;
    if (rigChanged() && eye.y>6.34) {
        if (ray.y>=0.0) { return vec4(0.0,0.0,0.0,1.0); }
        entry = (eye.y-6.34)/(-ray.y);
        if (depth-entry<2.11) { return vec4(0.0,0.0,0.0,1.0); }
        // The plumes recede with the terraces beneath them.
        float reach = 1.0+0.07*max(0.0,eye.y-4.0);
        veil = smoothstep(0.0,4.0,entry)*smoothstep(29.0*reach,47.51*reach,depth);
        if (veil>=1.0) { return vec4(0.0,0.0,0.0,1.0); }
    }
    float stride = (min(depth-entry,28.1)-2.1)/36.0;
    float trans = 1.0;
    vec3 glow = vec3(0.0);
    float scatter = 0.243+0.757*pow(sat(dot(ray,sunDir)),3.63);
    for (int i = 0; i < 36; i++) {
        float d = (float(i)+jitter)*stride+2.1;
        vec3 p = eye+ray*(entry+d);
        if (p.y < 0.0 || p.y > 6.345) { break; }
        vec2 fog = vapor(p);
        if (fog.x < 0.004) { continue; }
        float edge = noise2(p.xy*4.71+vec2(0.73*sin(t)+1.41*fog.x+1.17*sin(p.z*TAU/8.0),0.56*cos(t)+0.94*sin(p.z*TAU/3.0)));
        float dens = fog.x*(0.141+1.27*sq(edge))*smoothstep(3.4,7.41,d)*(1.0-smoothstep(22.0,28.1,d));
        float alpha = 1.0-exp(-1.64*steam*dens*stride);
        vec3 light = vec3(0.133,0.148,0.189)+vec3(1.79,0.917,0.39)*(fog.y/fog.x)*scatter*(0.47+sunlight);
        glow += light*alpha*trans;
        trans *= 1.0-alpha;
    }
    return vec4(glow*(1.0-veil),mix(trans,1.0,veil));
}
vec4 draw(vec2 uv) {
    ivec2 size = ivec2(textureSize(landTex,0));
    ivec2 id = min(ivec2(uv*vec2(size)+vec2(0.0008)),size-ivec2(1));
    float depth = texelFetch(landTex,id,0).a;
    // Wrap the interleaved gradient in fixed point before conversion.
    // This keeps the steam jitter in phase on both renderers.
    uvec2 cell = uvec2(id) / 2u;
    uint phase = cell.x*288237660u+cell.y*25070368u;
    float gradient = float(phase >> 8u)*(1.0/16777216.0);
    float jitter = 0.21+0.58*fract(52.9829189*gradient);
    return applySteamPlumes(station(),gaze(uv),depth,TAU*fract(time),dawn(),jitter);
}

void main() { fragColor = draw(v_texCoord); }
