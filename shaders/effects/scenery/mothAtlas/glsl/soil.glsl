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
uniform float flight;
uniform float wingbeat;
uniform float silkTint;
uniform float lanterns;
uniform float mist;
uniform float ripples;
uniform float motes;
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

float polarity(float x) { return 2.0*step(0.0,x)-1.0; }

vec2 site(vec2 coord) {
    return (coord-vec2(384.0,12.0))*0.0546875;
}
float bank(vec2 p) {
    float meander = 0.409*sin(1.117*p.y+0.17)*smoothstep(1.21,5.97,p.y);
    float x = abs(p.x+0.071*sin(2.11*p.y+0.029*p.x)+meander);
    float coast = x-0.613-0.087*sin(p.y*1.761)+0.074*cos(p.y*4.81);
    float h = 0.413*coast+0.429*max(0.0,x-1.37);
    h += smoothstep(0.87,3.97,x)*smoothstep(1.91,6.71,p.y)*(0.37+0.917*noise2(p*0.57));
    h += 0.071*noise2(p*vec2(6.77,19.53))*smoothstep(0.417,1.391,x);
    float rocks = noise2(p*vec2(3.367,2.714))+0.43*noise2(p*11.91);
    float steppe = 0.073*exp(-sq((p.y-4.019+0.173*sin(p.x*6.97))*3.71));
    h += steppe*(0.63+0.79*rocks);
    // The banks crest under the tree roots and level out behind them.
    h = min(h,2.47+0.391*noise2(p*0.717));
    return h+0.306*(rocks-0.697)+0.041*cos(5.81*x+2.311*p.y);
}

// One world-space height field anchors both creek banks and their reflections.
vec4 draw(vec2 pixel) {
    float h = bank(site(floor(pixel)));
    return vec4(h,0.0,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
