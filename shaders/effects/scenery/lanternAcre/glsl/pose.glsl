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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float draft;
uniform float flame;
uniform sampler2D landTex;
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
    for (int i = 0; i < 6; i++) {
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
float ridge(float d, float w) { return exp(-sq(d/w)); }
float flank(float x) { return mix(-1.0,1.0,step(0.0,x)); }
vec3 safeUnit(vec3 p) { return p*inversesqrt(max(1.0e-12,dot(p,p))); }

vec4 contour(vec2 p) {
    vec2 uv = vec2(p.x/(2.88*(3.0+p.y))+0.5,log(max(0.0001,1.0+0.25*p.y))/3.2);
    vec2 q = clamp(uv*vec2(1024.0,640.0)-vec2(0.5),vec2(0.0),vec2(1022.99,638.99));
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(landTex,i,0),texelFetch(landTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(landTex,i+ivec2(0,1),0),texelFetch(landTex,i+ivec2(1,1),0),f.x),f.y);
}

// Keep swarms in depth bands. Each launch site has an independent
// crosswind and each light rolls slightly on its own bamboo hoop.
vec4 draw(vec2 pixel) {
    float t = 6.28318530718*fract(time);
    float i = floor(pixel.y);
    float g = floor(i/8.0);
    float u = hashCell(ivec2(vec2(i,73.0)));
    float b = hashCell(ivec2(vec2(i,51.0)));
    float c = hashCell(ivec2(vec2(i,117.0)));
    float key = hashCell(ivec2(vec2(i,29.0)));
    float phase = 6.28318530718*key;
    float a = t+phase;
    float r = 0.071+0.143*hashCell(ivec2(vec2(i,35.0)));
    float z = 19.0+g*4.82+u*9.78;
    float x = 1.42*(hashCell(ivec2(vec2(g,85.0)))-0.445);
    x += (b-0.5)*0.247+0.031*sin(a);
    float y = (0.191-0.0079*g)*(c+0.23)+0.033*sin(a+3.741*u)-0.031;
    y += (0.037+0.073*(1.0-g/25.0))*(draft-0.5);
    vec3 center = vec3(x*z,1.31+z*y,z);
    vec3 axis = normalize(vec3(0.201*sin(a)+0.067*cos(2.0*t),1.0,0.16*cos(a)));
    float yaw = phase+0.87*sin(a);
    if (g<1.0) {
        r = 0.064+0.054*c;
        center = vec3(-9.83+21.9*u+0.573*sin(a),1.833+2.87*c+0.66*cos(a)+draft,16.19+4.41*b);
        if (i==0.0) {
            r = 0.921;
            center = vec3(-1.769+0.311*sin(t+0.214),3.146+0.28*(draft-0.41)+0.21*sin(t+0.32),5.157+0.331*cos(t));
            axis = normalize(vec3(0.164+0.171*sin(t+0.2),1.0,0.062+0.023*cos(2.0*t)));
            yaw = 0.171+0.863*sin(t+0.05);
        }
        if (i==1.0) {
            r = 0.472;
            center = vec3(0.887+0.61*sin(t+0.25),2.633+0.33*(draft-0.51)+0.381*sin(t+0.57),9.391+0.613*sin(t));
            axis = normalize(axis+vec3(0.0,0.0,0.136));
        }
        if (i==2.0) {
            r = 0.359;
            center = vec3(4.897+0.793*sin(t+0.357),4.62+0.37*cos(2.0*t+1.423),15.873+0.817*cos(t));
        }
    }
    if (g>=19.0) {
        // Follow the contours of the planted banks. The launch lamps
        // share the paper, shadow and reflection paths of the flyers.
        float tier = g-19.0;
        float place = i-8.0*g;
        float lateral = (place-5.29)*(1.121+0.583*tier)+0.54*(u-0.5);
        if (tier<0.5) { lateral = -7.13+1.016*place+0.31*(u-0.5); }
        if (tier>2.5) { lateral -= 0.813*tier; }
        float left = 0.0;
        float rightZ = 56.0;
        for (int n = 0; n<14; n++) {
            float m = (left+rightZ)*0.5;
            if (contour(vec2(lateral,m)).x > tier) { rightZ = m; } else { left = m; }
        }
        r = 0.028+0.027*b+0.0049*tier;
        center = vec3(lateral,0.12-0.37*tier+1.51*r,rightZ);
        axis = vec3(0.0,1.0,0.0);
        yaw = phase;
    }
    vec3 right = normalize(cross(axis,vec3(sin(yaw),0.0,cos(yaw))));
    vec3 front = cross(right,axis);
    if (pixel.x<1.0) { return vec4(center,key); }
    if (pixel.x<2.0) { return vec4(right,r); }
    if (pixel.x<3.0) { return vec4(axis,1.174*r); }
    return vec4(front,r);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
