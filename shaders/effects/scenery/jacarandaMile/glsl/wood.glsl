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
uniform float flowers;
uniform float breeze;
uniform float sunlight;
uniform float petals;
uniform float wetness;
uniform float lamps;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float season() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float street(float z) {
    float a = 6.28318530718 * fract(z / 40.0);
    return 0.78 * sin(a - 0.17) + 0.14 * cos(a * 2.0 + 1.271);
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

vec3 authoredEye() {
    float z = 40.0*fract(travel);
    return vec3(street(z)-0.711+1.291*(approach-0.5),0.974+0.966*altitude+0.039*sin(4.0*season()),z);
}
vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    vec3 eye = rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.11);
    // Follow the grade below the kerb and clear the balconies on a lateral crane.
    float grade = 0.201+12.21*smoothstep(5.81,8.31,abs(eye.x));
    float lift = max(0.0,0.91-abs(eye.y-grade));
    eye.y = max(eye.y,grade)+lift*lift/3.64;
    eye.z = 40.0*fract(eye.z/40.0);
    return eye;
}
// Trace horizontal sections of cast iron in the vertical plane of the ray.
// Each bevel is a cone clipped between the two profile heights.
vec2 profilePoint(int i) {
    if (i==0) { return vec2(0.143,0.279); }
    if (i==1) { return vec2(0.217,0.279); }
    if (i==2) { return vec2(0.239,0.237); }
    if (i==3) { return vec2(0.343,0.237); }
    if (i==4) { return vec2(0.372,0.256); }
    if (i==5) { return vec2(0.391,0.256); }
    if (i==6) { return vec2(0.441,0.187); }
    if (i==7) { return vec2(0.897,0.151); }
    if (i==8) { return vec2(0.931,0.213); }
    if (i==9) { return vec2(0.967,0.213); }
    if (i==10) { return vec2(0.992,0.173); }
    if (i==11) { return vec2(1.039,0.161); }
    if (i==12) { return vec2(1.067,0.186); }
    if (i==13) { return vec2(1.121,0.109); }
    if (i==14) { return vec2(1.311,0.091); }
    return vec2(1.49,0.08);
}

vec3 trunk(float k, float id, float signX) {
    float u = k/4.0;
    float x = 0.271*sin(k*1.21+id*1.1)*u-signX*(0.193*u+0.37*u*u);
    float y = 3.371+0.471*hashCell(ivec2(vec2(id,171.0)));
    return vec3(x,y*u-0.117,u*0.471*sin(id*31.0+k*0.571));
}
vec3 bough(float k, float id, float side, float v) {
    float seed = id * 7.3 + k * 1.89;
    float pitch = 0.22 + 0.30 * hashCell(ivec2(vec2(k, id + 21.0)));
    vec3 start = trunk(3.0 + step(1.5, k), id, side);
    vec3 dir = vec3(0.0);
    if (k < 0.5) { dir = vec3(-side * 5.25, 2.15, 1.05); }
    else if (k < 1.5) { dir = vec3(-side * 3.65, 2.38, -3.75); }
    else if (k < 2.5) { dir = vec3(-side * 3.55, 3.35, 3.65); }
    else if (k < 3.5) { dir = vec3(side * 1.45, 3.25, -2.65); }
    else { dir = vec3(side * 1.65, 3.45, 2.75); }
    // A pair of shorter crowns opens a sightline to the ridge.
    if (id>=2.0 && id<4.0 && k<2.71) {
        dir.x *= 0.557;
        dir.y *= 0.861;
    }
    float arch = sin(v * 3.14159265) * (0.37 + 0.21 * hashCell(ivec2(vec2(id, k + 9.0))));
    vec3 curl = vec3(
        0.169 * cos(seed + v * 10.81),
        arch + pitch * sin(v * 4.37) + 0.16 * sin(seed) * sin(v * 6.283),
        0.193 * sin(3.01 * seed + v * 8.4)
    );
    curl += vec3(1.15 * sin(seed * 3.31), 0.78 * sin(seed), 0.68 * cos(seed)) * v;
    // Curl terminal wood up through the blossom masses. Keep the
    // curvature continuous where secondary limbs leave the arch.
    float sweep = (0.381+0.111*sin(3.37*id))*v*v*v;
    if (k<0.51) { sweep *= 1.951; }
    return start + v * dir + curl * smoothstep(0.0, 0.22, v)+vec3(0.0,sweep,0.0);
}
float boughRadius(float v, float id, float k) {
    float base = 0.255 + 0.036 * hashCell(ivec2(vec2(id, k + 3.0)));
    return base * pow(max(0.0, 1.0 - v), 1.53) + 0.008;
}
vec3 twig(float k, float j, float id, float side, float u) {
    float r = hashCell(ivec2(vec2(id+3.0*j,11.0+k)));
    float az = 2.3971*j+1.91*k+id*3.11;
    float v = min(0.875,0.25+floor(0.5*j)*0.25);
    vec3 start = bough(k,id,side,v);
    vec3 dir = vec3(cos(az),0.271+0.611*r,sin(az))*(0.831+1.197*r);
    if (j>5.5) {
        vec3 tip = bough(k,id,side,1.0)-start;
        dir = 0.49*dir+1.17*tip+vec3(0.0,0.19,0.0);
    }
    float wind = breeze*sin(2.0*season()+id*3.17+1.391*k);
    vec3 bend = vec3(0.073*sin(az),0.109+0.051*cos(az),0.078*cos(az));
    vec3 motion = vec3(0.141*wind,0.051*cos(az+season()),0.041*wind);
    return start+(dir+motion)*u+bend*(1.0-abs(u-0.61)*mix(1.0/0.61,1.0/0.39,step(0.61,u)));
}
// Grow the same hierarchy on each side of the seam. Segment endpoints
// are stored relative to the eye to preserve precision at the nearest tree.
vec4 draw(vec2 pixel) {
    if (pixel.y>=32.0 && pixel.y<33.0) { return vec4(profilePoint(int(pixel.x)),0.0,0.0); }
    int tree = int(pixel.y)/2;
    bool bend = pixel.y>=33.0;
    if (bend) { tree = int(pixel.y)-33; }
    int order = tree%8;
    float id = float(order);
    float side = 2.0*float(order%2)-1.0;
    float z = 9.73+10.0*float(order/2)+side*0.761+1.317*(hashCell(ivec2(vec2(id,11.0)))-0.5);
    float x = street(z)+side*(4.811+0.31*hashCell(ivec2(vec2(id,3.0))));
    vec3 eye = camera();
    float dz = 40.0*fract((z-eye.z+8.0)/40.0)-8.0+40.0*float(tree/8);
    vec3 root = vec3(x-eye.x,-eye.y,dz);
    int index = int(pixel.x);
    float end = float(int(pixel.y)%2);
    if (bend) { end = 0.61; }
    vec3 p = vec3(0.0);
    float size = 0.0;
    if (index>=90) {
        float g = float(index-90);
        float theta = g*1.04719755+id*1.372;
        vec3 axis = vec3(sin(theta),0.0,cos(theta));
        float f = hashCell(ivec2(vec2(g,id+37.0)));
        vec3 buttress = trunk(1.0,id,side)+axis*(0.137+0.122*f);
        vec3 toe = vec3(axis.x*0.681,0.0,axis.z*1.101)*(0.681+0.421*f)+vec3(0.0,0.093,0.0);
        p = mix(buttress,toe,end);
        size = mix(0.244,0.081+0.068*f,end);
    } else if (index < 4) {
        float k = float(index)+end;
        p = trunk(k,id,side);
        size = 0.491-0.059*k+0.266*bell(k*1.57);
    } else if (index < 44) {
        float k = float((index-4)/8);
        float v = (float((index-4)%8)+end)*0.125;
        p = bough(k,id,side,v);
        size = boughRadius(v,id,k);
    } else if (index < 84) {
        float k = float((index-44)/8);
        float j = float((index-44)%8);
        p = twig(k,j,id,side,end);
        size = (0.057-0.039*floor(j/2.0)/3.0)*(1.0-0.71*end);
        if (end > 0.9) { size = 0.79+0.531*hashCell(ivec2(vec2(j+id*17.31,k+7.0))); }
    } else {
        float k = float((index-84)%5);
        float j = 2.0*floor(float(index-84)/5.0);
        vec3 dir = vec3(sin(17.71*k+j),0.391,cos(id*7.19+j));
        p = twig(k,j,id,side,0.61)+dir*(0.971*end);
        size = 0.039;
        if (end > 0.5) { size = 0.611+0.371*hashCell(ivec2(vec2(id,float(index)))); }
    }
    if (index>=44 && index<90 && end>0.9) {
        float openSky = 1.0-smoothstep(0.37,2.731,abs(p.x+x-street(z+p.z)));
        size *= 1.0-0.31*openSky;
    }
    return vec4(root+p,size);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
