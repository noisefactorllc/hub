#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

// Cache the animated terrain height and dust density in separate texture channels.
precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float rift;
uniform float sunHeight;
uniform float dust;
uniform float wind;
uniform float ash;
uniform float unfold;
uniform float upheaval;
uniform float particles;
uniform float focus;
uniform float aperture;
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

// Integer avalanche keeps the same masonry and rock field on both backends.
float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    uvec2 cell = uvec2(ivec2(floor(p))) * uvec2(1597334677u,3812015801u);
    uvec2 next = cell + uvec2(1597334677u,3812015801u);
    uvec4 h = uvec4(cell.x,next.x,cell.x,next.x) ^ uvec4(cell.y,cell.y,next.y,next.y);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    vec4 r = vec4(h ^ (h >> 16u))*2.32830643654e-10;
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(r.x,r.y,f.x),mix(r.z,r.w,f.x),f.y);
}

float strata(vec2 origin) {
    vec2 p = origin;
    float v = 0.0;
    float a = 0.52;
    for (int i = 0; i < 5; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

// A single pair of neighbouring cell distances controls both the
// displaced salt lip in the height field and its glancing highlights.
vec4 mineral(vec2 p) {
    vec2 base = floor(p);
    vec2 f = fract(p);
    float nearest = 8.0;
    float second = 8.0;
    vec2 pore = vec2(0.0);
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 g = vec2(float(i),float(j));
            vec2 cell = base+g;
            vec2 seed = vec2(hashCell(ivec2(cell+vec2(13.0,29.0))),hashCell(ivec2(cell+vec2(57.0,83.0))));
            vec2 r = f-g-vec2(0.19)-0.62*seed;
            float d = dot(r,r);
            if (d < nearest) {
                second = nearest;
                nearest = d;
                pore = r;
            } else { second = min(second,d); }
        }
    }
    return vec4(sqrt(nearest),sqrt(second)-sqrt(nearest),pore);
}

float saltJoint(vec2 p) {
    vec2 warp = vec2(noise2(p*2.77),noise2(p*7.13));
    return mineral(p*vec2(0.504,0.604)+warp*vec2(0.073,0.028)).y;
}

float basin(vec2 p) {
    float phase = 6.28318530718*fract(time);
    float wave = sin(0.61*p.x+0.36*p.y-2.0*phase+1.6*sin(p.y*0.28+phase));
    float channel = abs(7.2*sin((p.x-1.85*sin(p.y*0.34)-0.055*p.y)*0.14));
    float heave = upheaval*pow(0.5+0.5*wave,4.0);
    float bed = smoothstep(0.92,6.4,channel+1.9*noise2(p*0.65));
    vec2 q = p*vec2(0.34,0.56);
    float ridge = strata(q+vec2(noise2(q*1.7),0.0));
    float rock = 0.035*ridge+bed*((1.42+2.0*heave)*ridge*ridge-0.085+0.47*heave);
    float joint = saltJoint(p);
    float lip = smoothstep(0.0,0.093,joint)*(1.0-smoothstep(0.098,0.31,joint));
    float uplift = 0.064*lip-0.017*(1.0-smoothstep(0.0,0.075,joint));
    // Crags rise in ledges along an inclined bedding plane.
    float layer = 3.52*rock+0.17*p.x-0.063*p.y+0.29*noise2(p*1.34);
    float face = rock+0.087*(smoothstep(0.39,0.61,fract(layer))-fract(layer));
    float shelf = smoothstep(0.17,0.59,rock)*(0.37+0.57*noise2(p*vec2(4.6,2.1)));
    return mix(rock,face,shelf)+uplift*(0.47+0.69*ridge)*(1.0-smoothstep(0.12,0.43,rock));
}


void main() {
    vec2 uv = gl_FragCoord.xy/768.0;
    vec2 origin = floor(vec2((travel-0.5)*72.0,(approach-0.5)*10.0)*16.0)/16.0;
    if (rigChanged()) {
        // Shift the height cache toward the look direction, snapped to the world grid.
        vec2 lead = 18.0*(rigDirection(vec3(0.0,0.0,1.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0)).xz-vec2(0.0,1.0));
        origin = floor((rigOrigin(vec3((travel-0.5)*72.0,1.9+3.9*altitude,(approach-0.5)*10.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0).xz+lead)*16.0)/16.0;
    }
    // Red stores terrain height. Green stores the drifting dust density field.
    vec2 groundPoint = origin+(uv-vec2(0.5,0.0))*48.0;
    float phase = 6.28318530718*fract(time);
    vec2 orbit = vec2(cos(phase),sin(phase));
    vec2 p = uv*vec2(24.0,16.0)-vec2(10.0,3.0);
    float billow = strata(p+0.35*vec2(noise2(p*2.1+orbit*0.2),noise2(p*1.7)));
    // Cache finer shear in the same volume slice as the broad dust banks.
    vec2 streak = p*vec2(1.9,5.8)+vec2(0.73,1.37)*(billow-0.5)+orbit*0.56;
    float gust = noise2(streak)+0.44*noise2(2.47*streak+orbit);
    fragColor = vec4(basin(groundPoint),billow,gust,1.0);
}
