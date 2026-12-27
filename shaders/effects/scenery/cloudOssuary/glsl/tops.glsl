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
uniform float breath;
uniform float curl;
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

// Cumulus field. Convex tops share a softly eroded boundary between
// lobes. Larger lobes shed successively smaller caps in the same wind.
float caps(vec2 p) {
    float a = 2.0;
    float b = 2.0;
    for (int i = 0; i<9; i++) {
        vec2 c = floor(p)+vec2(float(i%3),float(i/3))-vec2(1.0);
        vec2 q = p-c-vec2(hashCell(ivec2(c)),hashCell(ivec2(c+vec2(17.0,71.0))));
        float d = dot(q,q);
        b = min(b,max(a,d));
        a = min(a,d);
    }
    return sqrt(sat(1.0-1.14*a))*(0.73+0.27*smoothstep(0.0,0.39,b-a));
}

vec4 draw(vec2 pixel) {
    vec2 p = pixel/512.0;
    vec2 drift = vec2(cos(fract(time)*6.28318530718),sin(fract(time)*6.28318530718));
    float f = fbm(p*7.971);
    vec2 q = p*9.471+vec2(0.713*f,0.44*f);
    float large = caps(q);
    float small = caps(q*2.796+vec2(0.33*f)+drift*0.19);
    float details = 0.621*caps(q*6.53+drift*0.47)+0.279*noise2(q*16.17)+0.1*noise2(q*21.1-drift);
    return vec4(f,large,small,details);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
