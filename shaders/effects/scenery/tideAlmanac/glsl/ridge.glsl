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

float bell(float a) { return exp(-a*a); }

// The far cliffs have a separate, coarser column pitch. The escarpment
// bends away in successive steps and thins out towards the headland.
vec4 draw(vec2 pixel) {
    vec2 key = floor(pixel);
    float layer = key.y;
    float z = 0.451*(key.x+0.5);
    float a = hashCell(ivec2(key));
    float b = hashCell(ivec2(key+vec2(31.0,19.0)));
    float ledge = fbm(vec2(0.129*z,0.67*layer));
    float height = 8.611+2.731*ledge-0.107*z;
    height += 1.191*floor(1.371*sin(z*0.371)+0.671*cos(z*0.511))*exp(-0.029*z);
    height += 0.59*hashCell(ivec2(vec2(floor(key.x/3.0),31.7*layer)));
    float depth = 0.71+0.611*floor(3.71*noise2(vec2(0.19*z,layer*0.37)))+0.219*a;
    if (layer==0.0) { height *= 0.379+0.511*ledge; }
    if (layer==1.0) { height += 0.17; }
    if (layer==2.0) { height *= 1.311; }
    height += 0.437*(b-0.5)+0.791*(noise2(vec2(0.611*z,3.17*layer))-0.51);
    height -= 1.71*bell((z-33.0)*0.261)+2.13*bell((z-51.71)*0.311);
    height *= 1.0-smoothstep(56.0+8.0*layer,83.0+7.0*layer,z);
    if (z<12.9 || height<0.019) { height = -31.0; }
    return vec4(depth,height,a,ledge);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
