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
uniform float umbra;
uniform float storm;
uniform float corona;
uniform float current;
uniform float flux;
uniform float lift;
uniform float mercury;
uniform float roughness;
uniform float dustfall;
uniform float focus;
out vec4 fragColor;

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
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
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

float bell(float x) { return exp(-x*x); }
float clockPhase() { return 6.28318530718*fract(time); }
// A meander whose wavelength increases down-valley.
float bend(float z) {
    float arm = 1.417-0.411*exp(-sq((z-4.79)*1.161))+0.233*sin(2.49*z+0.78);
    float curve = 1.579*cos(0.951*z+0.511)+0.973*cos(0.417*z+0.417);
    return mix(arm,curve,smoothstep(4.879,7.271,z));
}

vec2 channel(vec2 p) {
    float width = 1.011+0.131*cos(1.427*p.y)+0.12*sin(p.y*0.43)+0.022*p.y;
    return vec2(p.x-bend(p.y),width);
}

// Magnetic poles bind the wet basalt pools to their spike clusters.
vec2 poleSite(int k) {
    if (k == 1) { return vec2(4.73,7.17); }
    if (k == 2) { return vec2(-6.935,10.754); }
    if (k == 3) { return vec2(5.5,15.693); }
    if (k == 4) { return vec2(-6.37,6.17); }
    if (k == 5) { return vec2(2.613,11.12); }
    return vec2(-1.477,5.793);
}

float basin(vec2 x) {
    float depth = 4.0;
    for (int i = 0; i<6; i++) {
        vec2 q = (x-poleSite(i))*vec2(1.21,1.771);
        depth = min(depth,dot(q,q));
    }
    return depth;
}
vec4 crag(int id, float t) {
    float s = float(id);
    float split = 0.72+0.66*lift;
    float index = floor(s/3.0);
    float layer = s-3.0*index;
    vec3 anchor = vec3(-7.733,0.0,17.93);
    float size = 1.0;
    if (index == 1.0) { anchor = vec3(-8.617,0.0,39.88); size = 0.487; }
    if (index == 2.0) { anchor = vec3(-1.33,0.0,51.3); size = 0.281; }
    if (index == 3.0) { anchor = vec3(-16.71,0.0,60.13); size = 0.35; }
    if (index == 4.0) { anchor = vec3(29.04,0.0,65.39); size = 0.35; }
    float x = (0.067+0.093*layer)*sin(t+2.71*s);
    float h = 2.033+0.139*sin(t*2.0+index)+layer*(2.101+0.139*layer+0.58*(split-0.77));
    float r = 1.391+1.051*layer;
    return vec4(anchor+size*vec3(x,h,0.317*cos(t+2.27*s)),r*size);
}

// A single table holds the moving solids and their conservative extents.
// Streams of liquid beads advance by whole bead spacings each cycle.
vec4 draw(vec2 pixel) {
    float t = 6.28318530718*fract(time);
    int i = int(floor(pixel.y));
    float s = float(i);
    float a = hashCell(ivec2(vec2(s,9.0)));
    float b = hashCell(ivec2(vec2(s,12.0)));
    float c = hashCell(ivec2(vec2(s,67.0)));
    if (i < 15) { return crag(i,t); }
    if (i == 15) { return vec4(-2.461,0.459,3.671,0.711); }
    if (i == 16) { return vec4(-1.411,0.153,2.713,0.491); }
    if (i == 17) { return vec4(-7.22,0.51,8.73,1.09); }
    if (i == 18) { return vec4(4.74,0.34,5.14,1.06); }
    if (i < 144) {
        float z = 2.89+sq(b)*18.61;
        float x = (2.0*a-1.0)*(1.046*z);
        vec2 line = channel(vec2(x,z));
        float r = (0.103+sq(c)*0.516)*smoothstep(0.0,0.657,abs(line.x)-line.y);
        return vec4(x,0.313+0.063*c,z,r);
    }
    if (i < 288) {
        float k = floor((s-144.0)/48.0);
        vec4 slab = crag(int(k),t);
        float az = a*6.2831853+0.226*sin(t*2.0+c*49.0);
        float rad = (0.68+0.715*b)*slab.w;
        float h = slab.y+slab.w*0.37*(0.35+1.73*cos(az*8.0+t+c*21.0));
        float scale = 0.023+0.169*sq(c)*sq(c);
        return vec4(slab.x+rad*cos(az),h,slab.z+rad*sin(az),scale);
    }
    if (i < 384) {
        int clump = (i-288)/16;
        vec2 site = poleSite(clump);
        float ring = float((i-288)%16);
        float rad = sqrt(ring)*0.169;
        float az = ring*2.39996+0.31*a+float(clump);
        vec2 q = rad*vec2(cos(az),0.787*sin(az));
        float tall = (1.043-rad)*(0.633+0.437*c+0.151*cos(3.0*t+5.0*a));
        if (clump==0) { tall *= 1.211; }
        return vec4(site.x+q.x,0.413+tall*0.197,site.y+q.y,tall);
    }
    if (i>=528) {
        float f = s-528.0;
        float z = 2.451+14.71*b*b;
        float side = 1.0-4.0*fract(f*0.5);
        float x = bend(z);
        x += side*(channel(vec2(x,z)).y+0.231*(c-0.5));
        float h = 0.261+0.391*pow(a,4.0)+0.073*sin(t*2.0+f*7.1);
        return vec4(x,h,z,0.016+0.041*sq(c));
    }
    float g = floor((s-384.0)/48.0);
    float r = (s-384.0)-g*48.0;
    float u = fract(r/48.0+fract(time));
    float z = 3.371+21.31*(0.439*u+0.561*u*u);
    float theta = 0.537*z+g*1.723+0.296*sin(2.0*t+g);
    float arc = 0.487*(z-4.7)-0.711+0.197*cos(t);
    float x = 2.281+0.613*cos(arc)+0.183*z*sin(0.473*z);
    float h = 1.373+(0.537+0.471*current)*cos(arc-0.017)+0.137*cos(0.73*z+2.0*t);
    float scale = (0.017+0.101*sq(a))*(0.811+0.189*sin(t+b*6.28));
    if (g>0.5) {
        z += 3.97;
        x = 0.337*bend(z)+(1.137+0.219*z)*cos(theta)+3.317*(g-1.527);
        h = 0.741+(0.971+1.311*current)*(0.482+0.468*sin(theta+0.074*z));
        scale *= 0.711;
    } else {
        scale *= 1.0+0.451*exp(-sq((z-5.11)*0.391));
    }
    scale *= smoothstep(0.0,0.091,u)*(1.0-smoothstep(0.72,1.0,u));
    return vec4(x,h,z,scale);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
