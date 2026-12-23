#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float canopy;
uniform float sunbeams;
uniform float leaves;
uniform float mist;
uniform float warmth;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 32.0;

// The whole cell a value belongs to.
ivec2 cellOf(vec2 p) { return ivec2(floor(p*vec2(71.0,83.0)+vec2(4.0,3.0))); }
float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}

float trail(float z) {
    float a = z*TAU/PERIOD_Z;
    return 1.66*sin(a-0.16)-0.691*cos(2.0*a+0.62)+0.236*cos(3.0*a+0.74);
}
vec3 walker() {
    float z = PERIOD_Z*fract(travel);
    float t = TAU*fract(time);
    float x = trail(z)+1.18*(drift-0.5)+0.045*sin(2.0*t);
    return vec3(x,1.371+0.051*cos(3.0*t)+0.67*(altitude-0.5),z);
}
// Precompute the four lattice corners used by each patch of crown.
// The atlas spans the visible grove and wraps on the flight period.
vec4 draw(vec2 pixel) {
    float x = floor(pixel.x)-160.0+floor(walker().x);
    float y = floor(pixel.y);
    float y1 = y+1.0;
    if (y1>=288.0) { y1 = 0.0; }
    return vec4(hash21(cellOf(vec2(x,y))),hash21(cellOf(vec2(x+1.0,y))),
                hash21(cellOf(vec2(x,y1))),hash21(cellOf(vec2(x+1.0,y1))));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
