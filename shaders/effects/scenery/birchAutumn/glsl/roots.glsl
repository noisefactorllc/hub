#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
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
uniform sampler2D floorTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 32.0;

float wrapMod(float x, float m) { return x - m * floor(x / m); }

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
vec4 till(vec2 p) {
    vec2 q = vec2(clamp(p.x/0.046875+319.5,0.0,638.999),clamp(wrapMod(p.y*32.0-0.5,1024.0),0.0,1023.9999));
    ivec2 i = ivec2(q);
    ivec2 j = ivec2(i.x,(i.y+1)%1024);
    vec2 f = fract(q);
    return mix(mix(texelFetch(floorTex,i,0),texelFetch(floorTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(floorTex,j,0),texelFetch(floorTex,j+ivec2(1,0),0),f.x),f.y);
}

// Keep a single periodic census for the shadow caster and all tree limbs.
vec4 draw(vec2 pixel) {
    float row = floor(pixel.y);
    float rank = floor(pixel.x*0.5);
    float side = 2.0*float(int(pixel.x)%2)-1.0;
    vec2 id = floor(pixel);
    float a = hash21(cellOf(id));
    float b = hash21(cellOf(id+vec2(3.0,8.73)));
    float c = hash21(cellOf(id+vec2(9.0,2.11)));
    float z = row*2.0+0.148+1.704*a;
    float dx = 1.62+1.329*b+rank*(1.39+0.861*c);
    if (rank==0.0 && c>0.82) { dx += 1.914; }
    float x = trail(z)+side*dx;
    float bed = till(vec2(x,z)).x;
    float radius = mix(0.072,0.167,c);
    if (rank>1.0) { radius *= 0.84; }
    return vec4(x,bed-0.37,z,radius);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
