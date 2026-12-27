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
uniform sampler2D bedTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float clockPhase() { return 6.28318530718*fract(time); }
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
float vineView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

float walk() {
    if (!rigChanged()) { return 24.0*fract(travel); }
    float advance = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5).z;
    return 24.0*fract(travel+advance/24.0);
}

float bendX(float z) {
    float a = z*0.2617993878;
    return 1.117*sin(a)-0.351*cos(2.0*a+0.45);
}

vec4 filterbed(vec2 uv) {
    vec2 q = uv*vec2(512.0,768.0)-vec2(0.5);
    float col = q.x-255.5;
    float wing = max(0.0,abs(col)-319.5);
    if (wing>0.0) {
        q.x = 255.5+sign(col)*(319.5+2.0*wing/(1.0+sqrt(1.0+0.112*wing)));
    }
    q.x = clamp(q.x,-256.0,766.999);
    ivec2 a = ivec2(floor(q))+ivec2(256,0);
    vec2 f = fract(q);
    int y = a.y;
    int z = a.y+1;
    if (y<0) { y=767; }
    if (z>=768) { z=0; }
    vec4 l = texelFetch(bedTex,ivec2(a.x,y),0);
    vec4 r = texelFetch(bedTex,ivec2(a.x+1,y),0);
    vec4 s = texelFetch(bedTex,ivec2(a.x,z),0);
    vec4 t = texelFetch(bedTex,ivec2(a.x+1,z),0);
    return mix(mix(l,r,f.x),mix(s,t,f.x),f.y);
}
vec4 underfoot(vec2 xz) {
    vec2 st = vec2(xz.x/16.0+0.5,fract(xz.y/24.0));
    return filterbed(st);
}

vec4 draw(vec2 pixel) {
    float i = floor(pixel.y);
    float layer = floor(i/96.0);
    float j = i-96.0*layer;
    float rootZ = floor(walk())+layer;
    float k = wrap(rootZ);
    float slot = residue(j*17.0,96.0);
    float r = hashCell(ivec2(vec2(k,slot)));
    float a = hashCell(ivec2(vec2(k,slot+72.0)));
    float b = hashCell(ivec2(vec2(k,slot+196.0)));
    float c = hashCell(ivec2(vec2(k,slot+471.0)));
    float z = rootZ+(j+0.13+0.74*b)/96.0;
    float u = 0.3333333333*z;
    float center = mix(bendX(floor(u)*3.0),bendX(floor(u)*3.0+3.0),fract(u));
    float x = center;
    float y = 3.189;
    float side = 1.0-4.0*fract(slot*0.5);
    float kind = floor(r*5.999);
    float yaw = (a-0.5)*0.47;
    float phase = 6.28318530718*c;
    float breezeAt = 0.017+0.137*breeze;
    float bend = breezeAt*sin(2.0*clockPhase()+phase+0.17*x);
    float h = (0.59+0.61*a+0.13*c)*(0.43+0.77*blossom);
    float w = h*(0.26+0.093*b);
    if (slot>=48.0 && slot<76.0) {
        float group = floor((slot-48.0)*0.5);
        float s = hashCell(ivec2(vec2(k,group+193.0)));
        x += (group-6.5)*0.329+0.331*(s-0.5)+side*(0.071+0.109*c);
        y += 0.217*(s-0.33);
        h *= 0.791+0.33*s;
        w *= 0.98;
    } else if (slot>=76.0 && slot<90.0) {
        x += side*(2.03+0.49*r);
        y = 1.689+0.061*(c-0.35);
        if (slot>=83.0) { y=3.037; }
        h *= 0.93;
        w *= 0.91;
    } else if (slot>=90.0) {
        x += side*(1.83+0.47*b);
        y = 3.27;
        h = -0.51-0.29*c;
        w = 0.59+0.46*b;
        kind = 6.0+floor(1.999*r);
    } else if (slot<13.0) {
        x += 0.351*(slot-6.0)+0.347*(b-0.5);
        y += 0.13*(c-0.3);
    } else if (slot<19.0) {
        x += side*(2.19+0.19*(r-0.5));
        y = 1.671+0.031*sin(3.14159265*z);
        h *= 0.79;
        w *= 0.63;
    } else {
        kind = 6.0+floor(r*1.999);
        h = 0.52+0.41*c;
        w = 1.417*h;
        if (slot<26.0) {
            x += (slot-22.0)*0.69+0.57*(a-0.5);
            y = 3.51;
            h *= -0.71;
        } else if (slot<30.0) {
            x += side*2.191;
            y = 1.617;
            h *= -0.49;
            w *= 0.77;
        } else {
            float bank = 1.647+0.73*b;
            if (slot<36.0) {
                kind = 9.0;
                h *= 0.197+0.32*c;
                w = 1.37*h;
                bank = 1.571+0.697*b;
            } else if (slot<42.0) {
                bank = 2.19+2.31*b;
                if (r>0.43) { kind=8.0; }
                h *= 1.31+0.39*r;
                w *= 0.93;
            } else {
                bank = 4.13+1.91*b;
                kind = 8.0;
                h = 1.63+1.49*c;
                w = 1.371+1.11*a;
            }
            x = bendX(z)+side*bank;
            y = underfoot(vec2(x,z)).x-0.07;
        }
    }
    // Tie each spray into the nearest rafter or side rail. Let the
    // stalk spread out below the timber while its root stays still.
    float tie = 0.0;
    if (kind<6.0) {
        h = -min(h,y-1.901+1.69*smoothstep(0.97,1.87,abs(x-center)));
        float beam = 3.197;
        float rail = 1.09*clamp(floor((x-center)/1.09+0.5),-2.0,2.0);
        if (y<2.0) { beam=1.651; rail=2.193*side; }
        h += y-beam;
        y = beam;
        tie = center+rail-x;
        for (int k2 = 0; k2<4; k2++) {
            float station = (z+tie*yaw)/3.0;
            float here = 3.0*floor(station);
            tie = mix(bendX(here),bendX(here+3.0),fract(station))+rail-x;
        }
    }
    // The leafy shoots also start on the timber when seen from above.
    if ((slot>=19.0 && slot<30.0) || slot>=90.0) {
        float growth = vineView();
        float rail = 1.09*clamp(floor((x-center)/1.09+0.5),-2.0,2.0);
        float beam = 3.211;
        if (slot>=26.0 && slot<30.0) { rail = 2.193*side; beam = 1.651; }
        float anchor = center+rail-x;
        for (int k2 = 0; k2<4; k2++) {
            float station = (z+anchor*yaw)/3.0;
            float here = 3.0*floor(station);
            anchor = mix(bendX(here),bendX(here+3.0),fract(station))+rail-x;
        }
        tie = growth*anchor;
        h += 0.411*growth*(y-beam);
        y = mix(y,beam,growth);
    }
    if (pixel.x<1.0) { return vec4(x,y,z-walk(),kind); }
    if (pixel.x<2.0) { return vec4(w,h,yaw,bend); }
    return vec4(0.37+0.87*b,c,tie,phase);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
