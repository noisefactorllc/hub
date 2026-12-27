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
uniform float corrosion;
uniform float mistDepth;
uniform float wetness;
uniform float cutting;
uniform float sprayMist;
uniform float focus;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float clockPhase() { return 6.28318530718*fract(time); }

float arcY(float t) { return 5.617+0.717*cos(2.0*t)+0.147*sin(6.0*t); }

vec4 draw(vec2 pixel) {
    int i = int(pixel.x);
    float t = clockPhase();
    vec3 src = vec3(0.0);
    float f = float(i);
    float h = hashCell(ivec2(vec2(f,11.0)));
    float turnOff = hashCell(ivec2(vec2(f,77.0)));
    float r = hashCell(ivec2(vec2(f,21.0)));
    float phase = fract(time);
    float age = fract(phase*(8.0+floor(4.0*r))+h);
    float u = min(1.0,1.29*age);
    float fall = arcY(t)-0.117;
    vec3 vel = vec3(-1.51-1.76*r+0.291*cos(f*3.3),-0.171-2.171*h,(turnOff-0.51)*3.61);
    float grav = fall+vel.y;
    vec3 pos = src+vel*u-vec3(0.0,grav*u*u,0.0);
    vec3 v = vel-vec3(0.0,2.0*grav*u,0.0);
    if (age > 1.0/1.29) {
        float a = (age-1.0/1.29)*4.448;
        float jump = 0.41+2.31*h;
        pos += vec3(-1.71*r*a,jump*a*(1.0-a),a*(turnOff-0.5)*1.937);
        v = vec3(-1.71*r,jump*(1.0-2.0*a),(turnOff-0.5)*1.937)*3.0;
    }
    if (pixel.y < 1.0) { return vec4(pos,age); }
    return vec4(v,0.009+0.018*h);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
