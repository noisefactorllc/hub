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
uniform float orbHeight;
uniform float orbit;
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

float bell(float x) { return exp(-x*x); }

vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(320.0,86.0))*0.084;
    float lobe = smoothstep(0.417,5.37,abs(p.x-0.717));
    float coarse = fbm(p*0.811);
    float dust = fbm(p*vec2(3.71,4.87));
    float rubble = 0.231+1.741*coarse+0.517*(dust-0.5);
    float height = sq(lobe)*rubble+0.093*(coarse-0.577)+0.043*(dust-0.511);
    // A tilted scree fan below the fractured sill supports the smaller chips.
    float sill = sat(1.0-abs(p.y-3.571+0.271*p.x+0.971*(coarse-0.5))*0.83);
    float fault = smoothstep(-2.19,-0.79,-p.x-4.03);
    height += fault*sill*(0.637+0.49*(dust-0.5));
    return vec4(max(0.0,height),0.0,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
