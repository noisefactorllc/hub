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
uniform sampler2D clayTex;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

vec4 clayAt(vec2 p) {
    vec2 q = abs(fract(p/9.0)*2.0-vec2(1.0))*958.999;
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(clayTex,i,0),texelFetch(clayTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(clayTex,i+ivec2(0,1),0),texelFetch(clayTex,i+ivec2(1,1),0),f.x),f.y);
}
// Advect folds through a sheet tangent to the flame front. The first
// channels keep core emission and the hot curling boundary independent.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(256.0,1.0))/252.0;
    float t = fract(time);
    vec2 flow = vec2(p.x*0.619,p.y*0.337-9.0*t);
    vec4 roll = clayAt(flow+vec2(2.37,3.11));
    vec2 drift = vec2(roll.y-0.51,0.51-roll.x);
    vec4 mid = clayAt(flow*2.0+0.313*drift+vec2(0.071,0.317));
    vec2 eddy = vec2(mid.x-0.531,mid.y-0.517);
    vec2 q = flow+0.291*drift+0.091*eddy;
    vec4 fringe = clayAt(q*4.0);
    vec2 curl = 0.361*drift+0.117*eddy+0.019*(fringe.xy-vec2(0.51));
    float x = p.x+curl.x+0.093*p.y*sin(1.73*p.y+18.849556*t);
    float pockets = 0.31*cos(x*31.1+3.41*mid.y+2.391*roll.y);
    float edge = 0.693-0.477*p.y-3.311*x*x+0.41*curl.y+0.231*pockets;
    float n = 1.17*roll.x+0.439*mid.x+0.23*mid.y+0.13*fringe.x+0.051*fringe.y;
    float heatMap = edge+n-1.119;
    float shell = exp(-37.0*abs(heatMap-0.111));
    float core = smoothstep(-0.11,0.531,heatMap);
    float border = sat(1.0-abs(p.x));
    float gate = smoothstep(0.02,0.31,border)*(1.0-smoothstep(1.53,1.91,p.y));
    return vec4(heatMap,core*gate,shell*gate,gate);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
