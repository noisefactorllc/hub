#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float blossom;
uniform float sunbeams;
uniform float breeze;
uniform float moss;
uniform float petals;
uniform float drift;
uniform float warmth;
uniform sampler2D sprigsTex;
uniform sampler2D gardenTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float residue(float x, float p) { return x-p*floor(x/p); }
// Only integral row names come through here. Division followed by
// fract can round a row down by one after the walk wraps.
float wrap(float z) { return z-24.0*floor((z+0.5)/24.0); }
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


// Move the origin of the repeating scene, including the geometry caches.
// The camera stays at local z = 0 in the ray and tile passes.
float walk() {
    if (!rigChanged()) { return 24.0*fract(travel); }
    float advance = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5).z;
    return 24.0*fract(travel+advance/24.0);
}

float bendX(float z) {
    float a = z*0.2617993878;
    return 1.117*sin(a)-0.351*cos(2.0*a+0.45);
}

vec3 sun() { return normalize(vec3(0.883,1.0,0.937)); }

float field(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    float y = i.y-period*floor(i.y/period);
    float z = y+1.0;
    if (z>=period) { z=0.0; }
    return mix(mix(hashCell(ivec2(vec2(i.x,y))),hashCell(ivec2(vec2(i.x+1.0,y))),f.x),
               mix(hashCell(ivec2(vec2(i.x,z))),hashCell(ivec2(vec2(i.x+1.0,z))),f.x),f.y);
}
float periodic(vec2 p, float freq) { return field(p*freq,24.0*freq); }

vec4 filtergarden(vec2 uv) {
    vec2 q = uv*vec2(1024.0,320.0)-vec2(0.5);
    ivec2 a = ivec2(floor(q));
    vec2 f = fract(q);
    int y = a.y;
    int z = a.y+1;

    vec4 l = texelFetch(gardenTex,ivec2(a.x,y),0);
    vec4 r = texelFetch(gardenTex,ivec2(a.x+1,y),0);
    vec4 s = texelFetch(gardenTex,ivec2(a.x,z),0);
    vec4 t = texelFetch(gardenTex,ivec2(a.x+1,z),0);
    return mix(mix(l,r,f.x),mix(s,t,f.x),f.y);
}
vec4 atlas(float kind, vec2 uv) {
    vec2 coord = vec2(96.0*kind,0.0)+uv*vec2(96.0,320.0);
    if (kind>=6.0) {
        float i = kind-6.0;
        vec2 cell = vec2(residue(i,2.0),floor(i*0.5));
        coord = vec2(576.0,0.0)+(cell+vec2(uv.x,1.0-uv.y))*vec2(224.0,160.0);
    }
    return filtergarden(clamp(coord,vec2(0.5),vec2(1023.49,319.49))/vec2(1024.0,320.0));
}
// Project the overhead trellis and drooping blossoms onto a periodic
// light field. Points along one shaft share the same intercept.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(512.0,0.0))/36.0;
    float flank = max(0.0,abs(p.x)-7.0);
    p.x += sign(p.x)*0.73*flank*flank;
    vec2 towards = sun().xz/sun().y;
    vec2 ceiling = p+towards*3.19;
    float z = ceiling.y;
    float x = abs(ceiling.x-mix(bendX(3.0*floor(z/3.0)),bendX(3.0*floor(z/3.0)+3.0),fract(z/3.0)));
    float joist = abs(fract(z/3.0+0.5)-0.5)*3.0;
    float rafter = abs(fract(x/1.09+0.5)-0.5)*1.09;
    float bar = abs(fract(z/0.75+0.5)-0.5)*0.75;
    float frame = smoothstep(0.117,0.247,joist)*smoothstep(0.041,0.139,rafter)*smoothstep(0.031,0.079,bar);
    float beam = mix(frame,1.0,smoothstep(2.219,2.41,x));
    float leaves = periodic(ceiling,2.0)+0.71*periodic(ceiling,6.0)+0.49*periodic(ceiling,16.0);
    float gap = smoothstep(0.73,1.45,leaves);
    float opening = smoothstep(0.23,0.73,periodic(vec2(ceiling.x*0.61,z),0.5));
    float sunlit = mix(0.13,1.0,opening)*gap;
    float transmission = 1.0;
    if (x<3.93) {
        for (int k = 0; k < 2; k++) {
            float layer = floor(z)-float(k);
            int row = int(wrap(layer-floor(walk())));
            for (int j = 0; j < 13; j++) {
                int i = row*96+(17*j)%96;
                vec4 root = texelFetch(sprigsTex,ivec2(0,i),0);
                float h = (layer+fract(root.z+walk())-p.y)/towards.y;
                if (abs(root.x-p.x-h*towards.x)>1.071) { continue; }
                vec4 axis = texelFetch(sprigsTex,ivec2(1,i),0);
                float v = (h-root.y)/axis.y;
                vec4 tint = texelFetch(sprigsTex,ivec2(2,i),0);
                float flex = axis.w*v*v+0.019*sin(tint.w+4.71*v)*v;
                float lead = min(0.211,0.41*abs(tint.z));
                flex += tint.z*(1.0-smoothstep(0.0,0.039+lead,v));
                float u = (p.x+h*towards.x-root.x-flex)/axis.x+0.5;
                if (min(u,v)<0.0 || max(u,v)>1.0) { continue; }
                transmission *= 1.0-0.67*atlas(root.w,vec2(u,max(0.0,v-lead)/(1.0-lead))).w;
            }
        }
    }
    return vec4(sunlit*beam*transmission,opening,beam,gap);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
