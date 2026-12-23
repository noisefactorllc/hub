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
uniform float alpenglow;
uniform float snow;
uniform float clarity;
uniform float ripples;
uniform float mist;
uniform sampler2D clastTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float wrapMod(float x, float m) { return x - m * floor(x / m); }

#include "shared/sceneryHash.glsl"

float tarnCenterX(float z) {
    float a = z*(TAU/PERIOD_Z);
    return 0.62*sin(a)-0.28*cos(2.0*a+0.7);
}

// Periodic survey of the moraine. Each raised stone has several independent
// fracture planes and a rounded toe buried in the sediment.

vec2 rockShelf(vec2 xz, float repeatZ, int row, float abrasion) {
    float size = PERIOD_Z/repeatZ;
    vec2 q = vec2(xz.x*0.78,xz.y)/size;
    vec2 base = floor(q);
    vec2 best = vec2(0.0);
    for (int i = 0; i < 9; i++) {
        vec2 g = base+vec2(float(i%3),float(i/3))-vec2(1.0);
        vec4 seed = texelFetch(clastTex,ivec2(int(g.x)+48,int(wrapMod(g.y,repeatZ))+row),0);
        vec2 u = q-g-vec2(0.13)-seed.xy*0.74;
        float a = seed.x;
        float b = seed.y;
        vec2 axis = seed.zw;
        vec2 r = vec2(dot(u,axis),dot(u,vec2(-axis.y,axis.x)))/vec2(0.68,0.36+0.16*b);
        float radius2 = dot(r,r);
        if (radius2>=1.0) { continue; }
        float c = (inversesqrt(dot(axis,axis))-0.44)/0.64;
        float upper = min(0.68+0.28*a+0.27*r.x-0.32*r.y,0.82-0.37*r.x-0.21*r.y);
        upper = min(upper,1.06+0.90*r.y-0.15*r.x);
        float dome = sqrt(1.0-radius2);
        float clast = mix(min(dome*1.08,upper),dome,abrasion);
        float h = max(0.0,clast-0.18)*size*(0.22+0.39*c);
        if (h>best.x) { best = vec2(h,c); }
    }
    return best;
}

vec4 draw(vec2 pixel) {
    vec2 xz = pixel*vec2(0.045,0.0375)-vec2(14.4,0.0);
    float a = xz.y*TAU/PERIOD_Z;
    float x = xz.x-tarnCenterX(xz.y);
    float inlet = 4.32+1.10*sin(a+0.8)+0.39*sin(3.0*a-1.50);
    if (x>0.0) { inlet = 4.73+1.32*cos(a-0.5)+0.45*sin(2.0*a-0.58); }
    float fans = nm_scenery_mapped_noise(xz*vec2(0.37,0.25),6.0);
    float shale = nm_scenery_mapped_noise(xz*vec2(1.12,0.75),18.0);
    float sand = nm_scenery_mapped_noise(xz*vec2(5.83,6.0),144.0);
    float beach = abs(x)-inlet+0.78*(fans-0.50)+0.42*(shale-0.42);
    float floorY = -0.49+0.13*fans+0.08*shale+0.039*sand+0.37*smoothstep(-3.90,0.8,beach);
    float cliff = smoothstep(1.0,9.6,beach);
    floorY += cliff*(0.54+3.14*fans+0.59*shale);
    vec2 granite = rockShelf(xz,13.0,0,0.10);
    vec2 stones = rockShelf(xz,31.0,13,0.37);
    vec2 gravel = rockShelf(xz,85.0,44,0.64);
    float shelf = smoothstep(-1.64,0.75,beach+0.65*(fans-0.5));
    float bed = floorY+0.148*shelf;
    float slab = granite.x*shelf*(0.72+0.38*shale);
    float drumlin = stones.x*smoothstep(-2.9,0.9,beach+0.95*shale);
    float grit = gravel.x*(1.0-0.66*shelf);
    float seam = abs(2.0*nm_scenery_mapped_noise(vec2(2.51*xz.x+shale*0.23,1.875*xz.y),45.0)-1.0);
    float split = (1.0-smoothstep(0.011,0.11,seam))*0.12;
    float fracture = (shale-0.47)*0.22+0.085*(sand-0.5)-split;
    float h = bed+max(grit,max(slab*(1.0+fracture),drumlin+0.18*slab));
    h += smoothstep(0.01,0.16,h-bed)*(0.035*(sand-0.40)-0.18*split);
    float tuft = smoothstep(0.52,0.79,shale+0.13*sand)*smoothstep(0.035,0.15,h);
    h += tuft*(0.012+0.069*sand+0.045*seam);
    float tone = mix(gravel.y,stones.y,step(grit,drumlin));
    tone = mix(tone,granite.y,step(max(grit,drumlin),slab));
    return vec4(h,tone,shale,h-bed);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
