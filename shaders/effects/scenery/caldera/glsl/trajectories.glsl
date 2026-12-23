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
uniform float eruption;
uniform float wind;
uniform float charge;
uniform float river;
uniform float shimmer;
uniform float embers;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float rnd(float j) {
    return hashCell(ivec2(vec2(j,87.0)));
}

float sq(float x) {
    return x*x;
}

float scaleView() {
    return max(1.0/resolution.y,1.12/resolution.x);
}

vec2 view(vec2 pixel) {
    return (pixel-0.5*resolution)*scaleView();
}

vec2 summit(vec2 pixel) {
    return view(pixel)/(0.85+0.34*approach)+vec2(0.279*(travel-0.5),0.091*(altitude-0.5)+0.076);
}
// Evaluate trajectories once per fragment of rock for a seekable exposure.
vec4 draw(vec2 pixel) {
    float id = floor(pixel.x);
    float seed = rnd(121.0+id);
    float r = rnd(id+21.0);
    float side = (step(36.0,id)*2.0-1.0)*rnd(id+156.0);
    // Sample pressure at launch. Ejecta already in flight retain their
    // speed as the next surge builds in the vent.
    float rate = 3.0+floor(4.0*r);
    float age = fract(rate*fract(time)+rnd(id+245.0));
    float launch = 6.2831853*(fract(time)-age/rate);
    float surge = sq(sq(0.5+0.5*cos(3.0*launch-0.11)));
    float lift = 0.278+(0.613+0.453*surge)*seed*seed+0.13*surge;
    float vx = side*(0.107+0.174*r);
    float x = side*0.036+vx*age;
    vec2 point = vec2(x,age*(lift-(lift+0.32)*age));
    vec2 v = vec2(vx,lift-2.0*age*(lift+0.32));
    if (pixel.y<1.0) { return vec4(point,-(0.014+0.015*r)*v); }
    float size = 0.000611+0.00171*r*r;
    float k = smoothstep(0.0,0.028,age)*(1.0-smoothstep(0.72,0.979,age))*(0.52+0.69*surge);
    return vec4(vec3(3.63,0.143+(0.76+0.61*seed)*sq(1.0-age),0.034+0.14*surge)*k,size);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
