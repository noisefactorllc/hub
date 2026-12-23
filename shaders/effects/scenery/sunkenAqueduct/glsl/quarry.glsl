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
uniform float sunlight;
uniform float ripples;
uniform float mist;
uniform float motes;
uniform float focus;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float tile(vec2 p, vec2 count) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    ivec2 a = ivec2(l);
    ivec2 b = (a+ivec2(1)) % ivec2(count);
    return mix(mix(hashCell(a),hashCell(ivec2(b.x,a.y)),f.x),
               mix(hashCell(ivec2(a.x,b.y)),hashCell(b),f.x),f.y);
}

// Seamless pore, fracture and lime deposits for the entire arcade.
vec4 draw(vec2 pixel) {
    vec2 st = pixel/768.0;
    float a = tile(st*8.0,vec2(8.0));
    float b = tile(st*vec2(13.0,23.0),vec2(13.0,23.0));
    float c = tile(st*41.0,vec2(41.0));
    float d = tile(st*vec2(79.0,123.0),vec2(79.0,123.0));
    float e = tile(st*248.0,vec2(248.0));
    float f = tile(st*432.0,vec2(432.0));
    float v = 0.41*b+0.31*c+0.18*d+0.1*e;
    float pit = smoothstep(0.67,0.88,0.29*c+0.34*d+0.37*e);
    float shape = 0.44*v+0.21*d+0.109*e+0.09*f-0.153*pit;
    return vec4(shape,0.25*a+0.45*v+0.3*e,0.41*c+0.36*e+0.23*f-0.37*pit,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
