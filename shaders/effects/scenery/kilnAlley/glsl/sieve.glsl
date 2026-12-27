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
uniform float heat;
uniform float glaze;
uniform float focus;
uniform float motes;
uniform sampler2D latheTex;
out vec4 fragColor;

float turnTime() { return fract(time)*6.28318530718; }
float bell(float x) { return exp(-x*x); }
float gradeY(float z) { return 0.117*z; }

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
    float t = turnTime();
    float z = -0.041+0.79*(approach-0.5)+0.071*sin(2.0*t);
    return vec3(0.503+0.399*(travel-0.5),1.213+0.371*(altitude-0.5)+gradeY(z),z);
}
vec3 camera() {
    vec3 origin = shotEye();
    if (!rigChanged()) { return origin; }
    // Follow the grade between the firing chambers and the shelves.
    vec3 slide = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),3.5);
    float reach = 11.75;
    if (slide.z<0.0) { reach = 15.21; }
    float dz = slide.z/sqrt(1.0+(slide.z/reach)*(slide.z/reach));
    float z = origin.z+dz;
    float under = smoothstep(0.4,2.7,-z);
    float recentre = smoothstep(0.0,2.4,abs(dz));
    float mid = mix(origin.x,-0.095+under*0.153,recentre);
    float width = 0.758+under*0.213-mid;
    if (slide.x<0.0) { width = 1.033+mid; }
    float x = mid+slide.x/sqrt(1.0+(slide.x/width)*(slide.x/width));
    float ground = gradeY(z)+0.121*(min(0.0,z)-min(0.0,origin.z))+0.113*max(0.0,z-7.5);
    float bank = smoothstep(1.3,4.7,z);
    float head = origin.y-gradeY(origin.z)+0.229*bank;
    float clearance = head-0.673-0.245*bank;
    if (slide.y>0.0) {
        float gate = min(abs(z+6.8),abs(z+16.8));
        clearance = mix(2.01,3.79,smoothstep(0.73,3.1,gate))-head;
    }
    float climb = slide.y/clearance;
    return vec3(x,ground+head+slide.y/sqrt(1.0+climb*climb),z);
}

vec4 draw(vec2 pixel) {
    vec2 tile = floor(pixel);
    vec2 divisions = vec2(64.0,46.0);
    bool rear = false;
    if (rigChanged()) {
        divisions.x = 32.0;
        rear = tile.x>=64.0;
        if (rear) { tile.x -= 64.0; }
    }
    vec2 lo = tile/divisions-vec2(1.0);
    vec2 hi = lo+vec2(1.0)/divisions;
    vec2 low = vec2(1.0)-abs(lo);
    vec2 high = vec2(1.0)-abs(hi);
    vec4 words = vec4(0.0);
    for (int lane = 0; lane < 4; lane++) {
        uint mask = 0u;
        for (int j = 0; j < 20; j++) {
            int k = 20*lane+j;
            vec4 a = texelFetch(latheTex,ivec2(0,k),0);
            vec4 b = texelFetch(latheTex,ivec2(1,k),0);
            vec3 p = a.xyz-camera();
            float r = 1.1*a.w;
            if (rear) { p.z = -p.z; }
            if (p.z< -r) { continue; }
            vec2 n = (p.xy+vec2(r,b.x*1.01))*low-p.z*lo+abs(lo)*r;
            vec2 f = p.z*hi-(p.xy-vec2(r,0.0))*high+abs(hi)*r;
            if (min(min(n.x,n.y),min(f.x,f.y))>=0.0) { mask = mask | (1u<<uint(j)); }
        }
        words[lane] = float(mask);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
