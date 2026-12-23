#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float drift;
uniform float altitude;
uniform float sunbeam;
uniform float clarity;
uniform float caustics;
uniform float ripples;
uniform float foliage;
uniform float mist;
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

float tau() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
vec2 sunSlope() { return vec2(0.419,0.604); }
vec3 airSun() { return normalize(vec3(sunSlope().x,1.0,sunSlope().y)); }
vec3 underwaterSun() { return -refract(-airSun(),vec3(0.0,1.0,0.0),0.75019); }
vec3 camera() {
    float t = tau();
    return vec3((drift-0.5)*3.19+0.19*sin(t),1.41+1.07*(altitude-0.5)+0.069*cos(t),-8.217+0.491*sin(t-0.51));
}
vec3 sight(vec2 uv) {
    vec3 eye = camera();
    vec3 fwd = normalize(vec3(-0.071+0.269*eye.x,2.541+0.27*(eye.y-1.4),2.37)-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),fwd));
    vec3 up = cross(fwd,right);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.257);
    return normalize(fwd*0.859+p.x*right+p.y*up);
}
float smin(float a, float b, float k) {
    float h = sat(0.5+0.5*(b-a)/k);
    return mix(b,a,h)-k*h*(1.0-h);
}
// Tabulate the opening once in diamond coordinates. Neighboring
// radii occupy one texel so a march step takes just one read.
float rim(float u) {
    float x = 1.0-abs(u-2.0);
    float y = 1.0-abs(x);
    if (u>2.0) { y = -y; }
    vec2 n = normalize(vec2(x,y));
    float warp = noise2(n*4.39)+0.34*noise2(n*13.17);
    return 3.237+0.607*(warp-0.696)+0.391*n.x*n.y+0.673*(noise2(n*1.791)-0.5);
}
vec4 draw(vec2 pixel) {
    float a = rim((pixel.x-0.5)/1024.0);
    float b = rim((pixel.x+0.5)/1024.0);
    float leaf = 0.059*(foliage-0.68);
    return vec4(a-leaf,b-leaf,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
