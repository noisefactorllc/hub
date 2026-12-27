#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float revolve;
uniform float tide;
uniform float basalt;
uniform float rain;
uniform float patina;
uniform float ember;
uniform float storm;
uniform sampler2D bedTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float tauTime() { return 6.28318530718*fract(time); }
float seaLevel() { return 0.079*(tide-0.5)+0.013*sin(tauTime()*2.0); }

// Shore clusters share the same positions for attachment and shade.
vec2 shoal(float id) {
    if (id>=14.0 && id<32.0) {
        float groupIndex = floor((id-14.0)/3.0);
        float offset = id-15.0-3.0*groupIndex;
        vec2 rock = vec2(1.49,-1.93);
        if (groupIndex==1.0) { rock = vec2(-0.71,-1.91); }
        if (groupIndex==2.0) { rock = vec2(-1.43,-3.87); }
        if (groupIndex==3.0) { rock = vec2(1.44,-4.53); }
        if (groupIndex==4.0) { rock = vec2(-1.92,-6.68); }
        if (groupIndex==5.0) { rock = vec2(0.57,-7.93); }
        float arc = 2.39996*groupIndex;
        vec2 axis = vec2(cos(arc),sin(arc));
        return rock+0.159*offset*axis+0.079*sin(3.731*id)*vec2(-axis.y,axis.x);
    }
    float group = floor(id/3.0);
    float off = id-group*3.0;
    vec2 base = vec2(-0.271,1.791);
    if (group==1.0) { base = vec2(0.011,2.931); }
    if (group==2.0) { base = vec2(2.031,2.119); }
    if (group==3.0) { base = vec2(2.271,3.713); }
    if (id==12.0) { base = vec2(0.311,4.731); }
    return base+vec2(0.091*sin(3.731*id),0.149*(off-1.0));
}
vec4 atlas(vec2 p) {
    vec2 cell = ((p+vec2(7.0,1.0))/vec2(14.0,15.0))*768.0-vec2(0.5);
    vec2 q = clamp(cell,vec2(0.0,-640.0),vec2(1022.991,766.991));
    ivec2 a = ivec2(floor(q))+ivec2(0,640);
    vec2 f = fract(q);
    vec4 x = mix(texelFetch(bedTex,a,0),texelFetch(bedTex,a+ivec2(1,0),0),f.x);
    vec4 y = mix(texelFetch(bedTex,a+ivec2(0,1),0),texelFetch(bedTex,a+ivec2(1,1),0),f.x);
    return mix(x,y,f.y);
}

vec4 draw(vec2 pixel) {
    int i = int(pixel.x);
    float k = float(i);
    float j = float(i%80);
    float bedId = floor(k/80.0);
    float u = hashCell(ivec2(vec2(k,11.0)));
    float v = hashCell(ivec2(vec2(k,97.0)));
    float r = hashCell(ivec2(vec2(k,39.0)));
    float t = tauTime();
    float az = j*2.39996+0.19*r;
    float ring = 0.027*sqrt(j);
    vec2 base = shoal(bedId);
    vec2 q = base+ring*vec2(cos(az),sin(az))*vec2(0.731,1.0);
    float height = atlas(q).x;
    vec3 p = vec3(q.x,height-0.0051,q.y);
    float radius = 0.009+0.017*u*u;
    float kind = step(0.63,v);
    vec3 axis = normalize(vec3(1.111+0.67*cos(az),0.69+0.19*v,-0.731+0.819*sin(az)));
    float len = radius*(2.817-1.871*kind);
    if (bedId==13.0 || bedId>=32.0) {
        vec2 foot = vec2(0.317,2.331);
        if (j>=40.0) { foot = vec2(2.053,3.171); }
        if (bedId==32.0) {
            foot = vec2(-0.57,-1.763);
            if (j>=40.0) { foot = vec2(1.057,-2.265); }
        }
        if (bedId==33.0) {
            foot = vec2(-1.011,-3.517);
            if (j>=40.0) { foot = vec2(-2.217,-4.41); }
        }
        if (bedId==34.0) {
            foot = vec2(3.719,-4.463);
            if (j>=40.0) { foot = vec2(4.41,-5.137); }
        }
        if (bedId==35.0) {
            foot = vec2(-1.511,-6.517);
            if (j>=40.0) { foot = vec2(-0.17,-8.13); }
        }
        vec3 root = vec3(foot.x,max(seaLevel()-0.017,atlas(foot).x),foot.y);
        float phi = az+0.11*sin(t+3.19*k);
        float tilt = 0.71*sin(1.31*j+t)+0.171*cos(2.0*t-phi);
        vec3 dir = vec3(cos(phi),0.0,sin(phi));
        vec3 side = vec3(-dir.z*cos(tilt),sin(tilt),dir.x*cos(tilt));
        vec3 up = cross(side,dir);
        float reach = 0.19+0.261*v+0.039*sin(2.0*t+j);
        vec2 tip = root.xz+reach*dir.xz;
        float end = (max(seaLevel()+0.003,atlas(tip).x+0.011)-root.y)/up.y+0.039*u*u;
        float bend = 0.011+0.069*r*r+0.011*sin(t+phi);
        vec3 halfAxis = dir*(reach*0.5);
        if (pixel.y<1.0) { return vec4(root+halfAxis,reach); }
        if (pixel.y<2.0) { return vec4(dir,end); }
        if (pixel.y<3.0) {
            vec3 envelope = abs(halfAxis)+abs(up)*(abs(end)+bend)+abs(side)*0.081;
            return vec4(envelope,3.0);
        }
        return vec4(side,bend);
    }
    if (pixel.y<1.0) { return vec4(p+axis*len*0.53,radius); }
    if (pixel.y<2.0) { return vec4(axis,len); }
    return vec4(abs(axis)*len+vec3(radius),kind);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
