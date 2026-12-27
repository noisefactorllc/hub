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
uniform float erosion;
uniform float lamps;
uniform float sunlight;
uniform float haze;
uniform float motes;
uniform float focus;
uniform highp sampler2D pathTex;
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
vec3 camera() {
    float t = tau();
    float z = 3.931*approach-2.661;
    return vec3(-1.691+0.601*(travel-0.5)-0.307*z+0.131*sin(2.0*t),1.871+0.741*altitude+0.056*sin(8.0*t),z);
}
vec3 viewRay(vec2 uv) {
    float t = tau();
    float tall = 1.0-smoothstep(0.67,1.49,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.241);
    p = turn(p,0.019*sin(2.0*t)-0.016*cos(t));
    vec2 yz = turn(vec2(p.y,1.029-0.347*tall),0.011+0.061*(0.5-altitude)+0.026*cos(t));
    vec2 xz = turn(vec2(p.x,yz.y),0.202-0.098*(travel-0.5)-0.154*tall);
    return normalize(vec3(xz.x,yz.x,xz.y));
}


vec3 keyLight() { return normalize(vec3(-1.131,0.417,1.0)); }
float faceX(float z) { return 3.917-0.307*z; }
float lip(float z) {
    return -4.421+0.594*sin(0.841*z+0.33)+0.151*sin(1.78*z)+0.49*smoothstep(5.7,8.7,z);
}
float meander(float z) {
    return -12.97-0.494*z+3.831*sin(z*0.251+0.781)+1.13*sin(0.413*z)+1.317*sin(0.586*z);
}
float bench(float z) {
    return -3.01*smoothstep(14.71,18.41,z)-4.33*smoothstep(17.13,34.71,z)-3.69*smoothstep(34.71,41.19,z)-3.14*smoothstep(41.19,60.0,z);
}

vec4 trailAt(vec2 p) {
    vec2 q = (p+vec2(6.0,0.521))*vec2(73.0,61.0)-vec2(0.5);
    float over = min(q.x,0.0)/73.0;
    q = clamp(q,vec2(0.0),vec2(510.99,830.99));
    ivec2 i = ivec2(floor(q));
    vec2 f = fract(q);
    vec4 a = mix(texelFetch(pathTex,i,0),texelFetch(pathTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(pathTex,i+ivec2(0,1),0),texelFetch(pathTex,i+ivec2(1),0),f.x);
    return mix(a,b,f.y)+vec4(0.0,over,0.0,0.0);
}
vec4 draw(vec2 pixel) {
    float id = floor(pixel.x);
    float seed = hashCell(ivec2(vec2(id,13.0)));
    float rand = hashCell(ivec2(vec2(id,27.0)));
    float z = 1.82+0.64*id+0.411*rand;
    float r = 0.121+0.353*seed;
    if (id==2.0 || id==6.0) { r = 0.489; }
    if (id==0.0) { r = 0.449; }
    float edge = lip(z)+0.071*rand+0.12*seed+1.091*r+0.069;
    if (id>=15.0) {
        z = 1.211+0.691*(id-15.0)+0.21*seed;
        r = 0.311+0.89*rand;
        edge = -0.463-0.781*seed+0.43*sin(z);
    }
    if (id==0.0) { edge += 0.497*r+0.071; }
    float h = trailAt(vec2(edge,z)).x;
    float x = faceX(z)+edge;
    if (pixel.y>1.0) { return vec4(seed,rand,h,erosion); }
    float seat = 0.369;
    if (id==0.0) { seat = 0.197; }
    return vec4(x,h-seat*r,z,r);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
