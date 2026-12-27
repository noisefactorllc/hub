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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float heave;
uniform float wash;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sq(float a) { return a*a; }

float bell(float a) { return exp(-a*a); }

// A strand is a short burst from an impact. Each bead has its own
// launch time and velocity. The flight returns below the moving sea.
vec4 draw(vec2 pixel) {
    float j = floor(pixel.y);
    vec2 key = vec2(j,77.0);
    float c = hashCell(ivec2(key+vec2(13.0,53.0)));
    float seed = hashCell(ivec2(floor(pixel)));
    float burst = 3.0*fract(time)+0.137;
    float offset = 0.137*(c-0.47);
    vec3 impact = vec3(0.231,0.429,5.713);
    float strength = 1.0;
    if (j>=51.0) {
        impact = vec3(-1.319,0.431,6.91);
        offset -= 0.183;
        strength = 0.741;
    }
    if (j>=67.0) {
        impact = vec3(1.191,0.263,5.331);
        offset += 0.197;
        strength = 0.641;
    }
    float start = 0.063*(pixel.x/32.0-0.5)+0.031*seed;
    float flight = burst-offset-start+0.049;
    float age = fract(flight)*1.79;
    float eventNo = floor(flight)-3.0*floor(flight/3.0);
    vec2 id = key+vec2(0.0,319.0*eventNo);
    float a = hashCell(ivec2(id));
    float b = hashCell(ivec2(id+vec2(7.0,19.0)));
    float theta = 6.2831853*a+0.739*(hashCell(ivec2(floor(pixel)+vec2(17.3)))-0.5);
    float speed = (0.783+0.269*wash)*strength;
    float lift = speed*(4.13+4.419*b+(0.711+1.37*age)*(seed-0.5));
    vec2 outward = vec2(cos(theta),sin(theta));
    vec2 origin = outward*(0.091+0.291*c);
    vec2 velocity = outward*(0.757+2.271*(1.0-b*b))*speed;
    vec2 horizontal = origin+velocity*age;
    float spread = age*(0.139+0.891*age+0.319*seed);
    horizontal += spread*vec2(seed-0.69,hashCell(ivec2(floor(pixel)+vec2(71.0)))-0.5);
    float y = age*(lift-9.41*age)+0.39*spread*(seed-0.5);
    float size = hashCell(ivec2(floor(pixel)+vec2(0.0,49.0)));
    float radius = (0.0021+0.0103*size*sq(size)+0.0059*bell((age-0.139)*9.31))*speed;
    radius *= smoothstep(0.0,0.117,age)*smoothstep(-0.31,0.191,y);
    if (seed<0.317) { radius = 0.0; }
    return vec4(impact+vec3(horizontal.x,y,horizontal.y),radius);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
