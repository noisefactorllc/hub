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
uniform float filaments;
uniform float fluting;
uniform float spread;
uniform float undulation;
uniform float transmission;
uniform float dew;
uniform float veil;
uniform float focus;
uniform float aperture;
uniform float drift;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }

float phase() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float curl(float a, float t) {
    float lobe = 0.261*sin(3.0*a+0.313*sin(t)+0.71)+0.213*cos(5.0*a+0.57);
    float wave = 0.111*sin(9.0*a-0.41)+0.083*cos(14.0*a+0.31*sin(2.0*t));
    return lobe+wave+0.037*sin(23.0*a)+0.019*cos(41.0*a);
}
float border(float a) {
    return 2.451+0.163*sin(3.0*a-0.971)+0.119*cos(7.0*a-1.31)+0.071*sin(13.0*a+1.0)+0.033*cos(21.0*a);
}

float rise(float r, float radius, float wave) {
    float s = sat((r-0.43)/(radius-0.43));
    return s*(0.19+0.81*s)*wave+0.091*bell((s-0.889)*11.1)-0.139*bell((s-1.017)*15.11);
}
vec4 cluster(int i) {
    if (i == 0) { return vec4(1.591,0.0,4.371,1.0); }
    if (i == 1) { return vec4(-4.871,0.417,8.511,0.751); }
    if (i == 2) { return vec4(-2.771,0.131,9.971,0.651); }
    if (i == 3) { return vec4(-1.61,0.0,13.761,0.391); }
    if (i == 4) { return vec4(1.91,0.0,16.671,0.681); }
    if (i == 5) { return vec4(5.131,0.0,11.11,0.561); }
    if (i == 6) { return vec4(-2.217,0.19,-5.301,1.119); }
    if (i == 7) { return vec4(-6.29,0.359,-3.611,0.579); }
    if (i == 8) { return vec4(4.891,0.381,-3.731,0.781); }
    if (i == 9) { return vec4(-5.11,0.317,-10.27,0.731); }
    if (i == 10) { return vec4(1.713,0.233,-9.571,0.89); }
    if (i == 11) { return vec4(6.431,0.311,-8.917,0.571); }
    if (i == 12) { return vec4(-2.631,0.297,-13.319,0.617); }
    return vec4(3.811,0.383,-15.171,0.681);
}

vec3 curved(vec3 p, float id, float t) {
    float u = smoothstep(0.0,2.53,p.y);
    float s = 1.0-2.0*step(0.5,id);
    float lean = u*(0.039*s+0.107*sin(t+id)+0.173*sin(2.117*p.y+id));
    lean += step(0.5,id)*0.417*sin(1.831*id)*u;
    return vec3(p.x+lean,p.y,p.z-0.111*u*sin(t+id));
}

// The opposite side of the first stem and the rear stand retain the
// local cap angles, scaled before applying the inverse stalk bend.
vec4 capDew(float idx, float t) {
    float k = idx-168.0;
    float id = 6.0;
    float u = k;
    float count = 56.0;
    float seed = hashCell(ivec2(vec2(idx,17.0)));
    float size = 0.011+0.077*sq(seed);
    float az = hashCell(ivec2(vec2(idx,8.0)));
    if (k<56.0) {
        float phi = 3.141593*(k+az)/28.0;
        if (k<28.0) { id=0.0; }
        else { phi=6.2831853*(k-28.0+az)/28.0; }
        size*=0.37;
        float y = 0.419+0.951*hashCell(ivec2(vec2(idx,14.0)));
        float angle = phi+2.13*id;
        float r = 0.441+0.217*sq(sat(1.19-y))+0.017*sin(6.0*angle+2.0*y)+0.27*size;
        vec3 pos = vec3(r*cos(phi),y,r*sin(phi));
        vec4 body = cluster(int(id));
        vec3 rest = 2.0*pos-curved(pos,id,t);
        return vec4(body.xyz+body.w*rest,body.w*size*(0.47+0.631*dew));
    }
    if (k<112.0) { u=k-56.0; }
    else if (k<144.0) {
        float row = floor((k-112.0)/16.0);
        u=k-112.0-16.0*row;
        id=7.0+row;
        count=16.0;
    } else {
        float row = floor((k-144.0)/8.0);
        u=k-144.0-8.0*row;
        id=1.0+row;
        if (id>=6.0) { id+=3.0; }
        count=8.0;
    }
    vec4 body = cluster(int(id));
    float a = 6.28318530718*(u+0.531*az)/count+0.19*id;
    float phi = a-2.13*id;
    float radius = border(a)*(0.851+0.257*spread);
    float bead = size*(0.47+0.631*dew);
    float r = radius-0.028+0.35*bead;
    float wave = curl(a,t)*(0.47+0.81*undulation)+0.151*cos(a+1.13);
    float y = 2.448+rise(r,radius,wave)-0.32*bead;
    vec3 pos = vec3(r*cos(phi),y,r*sin(phi));
    vec3 rest = 2.0*pos-curved(pos,id,t);
    return vec4(body.xyz+body.w*rest,body.w*bead);
}

vec4 draw(vec2 pixel) {
    float t = phase();
    float idx = floor(pixel.x);
    if (idx>=168.0) { return capDew(idx,t); }
    float id = floor(idx/56.0);
    float u = idx-56.0*id;
    vec4 seed = cluster(int(id));
    float rand = hashCell(ivec2(vec2(idx,17.0)));
    float size = 0.011+0.077*sq(rand);
    float a = 6.28318530718*(u+0.53*hashCell(ivec2(vec2(idx,8.0))))/56.0;
    if (id>1.5) {
        id=0.0;
        if (u>36.0) { id=1.0; }
        seed=cluster(int(id));
        float arc = u-37.0*id;
        a = 2.731+(arc+0.171*rand)*(0.091+0.017*id)+id*2.13;
        size *= 0.641;
    }
    float phi = a-2.13*id;
    float r = border(a)*(0.851+0.257*spread)-0.011+0.41*size;
    float y = 2.442+rise(r,border(a)*(0.851+0.257*spread),curl(a,t)*(0.47+0.81*undulation)+0.151*cos(a+1.13))-0.371*size;
    if (idx>=56.0 && idx<112.0) {
        id = 0.0;
        seed = cluster(0);
        phi = -0.071-3.117*(u+rand)/56.0;
        y = 0.419+1.111*hashCell(ivec2(vec2(idx,14.0)));
        size *= 0.33;
        r = 0.441+0.217*sq(sat(1.19-y))+0.017*sin(6.0*phi+2.0*y)+size*0.41;
    }
    vec3 pos = vec3(r*cos(phi),y,r*sin(phi));
    vec3 rest = 2.0*pos-curved(pos,id,t);
    return vec4(seed.xyz+seed.w*rest,seed.w*size*(0.47+0.631*dew));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
