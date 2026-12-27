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
uniform float draft;
uniform float flame;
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

// Hyperbolic map of the hillside. Store the continuous contour index
// across the bank, its local relief and the wet edge in world coordinates.
vec4 draw(vec2 pixel) {
    vec2 uv = pixel/vec2(1024.0,640.0);
    float z = 4.0*(exp(uv.y*3.2)-1.0);
    float x = (uv.x-0.5)*2.88*(z+3.0);
    vec2 p = vec2(x,z);
    float moss = noise2(p*vec2(3.29,5.75));
    float seed = fbm(p*1.17);
    float swale = sin(0.847*x+0.397*z+0.43*sin(1.21*x));
    float curl = 0.94*sin(0.691*x-0.317*z)+0.79*swale;
    float wave = 0.543*sin(1.097*x+0.066*z+1.591*swale);
    float rise = x*1.01+0.031*x*x+z-5.4+0.91*curl+0.44*wave+0.67*sin(0.27*z+0.37*x)+0.213*(seed-0.5);
    float band = (sqrt(max(0.1,10.24+1.52*rise))-3.2)/0.76;
    float edge = 0.031+0.013*moss+0.016*seed;
    float grass = 0.067+0.053*seed+0.016*max(0.0,band);
    return vec4(band,edge,grass,moss);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
