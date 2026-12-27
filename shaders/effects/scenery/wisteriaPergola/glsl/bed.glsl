#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float blossom;
uniform float sunbeams;
uniform float breeze;
uniform float moss;
uniform float petals;
uniform float drift;
uniform float warmth;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float residue(float x, float p) { return x-p*floor(x/p); }
// Only integral row names come through here. Division followed by
// fract can round a row down by one after the walk wraps.

float bendX(float z) {
    float a = z*0.2617993878;
    return 1.117*sin(a)-0.351*cos(2.0*a+0.45);
}

float field(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    float y = i.y-period*floor(i.y/period);
    float z = y+1.0;
    if (z>=period) { z=0.0; }
    return mix(mix(hashCell(ivec2(vec2(i.x,y))),hashCell(ivec2(vec2(i.x+1.0,y))),f.x),
               mix(hashCell(ivec2(vec2(i.x,z))),hashCell(ivec2(vec2(i.x+1.0,z))),f.x),f.y);
}
float periodic(vec2 p, float freq) { return field(p*freq,24.0*freq); }

// Low, partly buried boulders beyond the verge. Wrap the seed row
// while retaining each centre's position across the seam.
vec2 outcrop(vec2 xz, float grit) {
    vec2 p = xz*vec2(0.771,0.875);
    vec2 cell = floor(p);
    float high = 0.0;
    float color = 0.0;
    for (int i = 0; i<9; i++) {
        vec2 offset = cell+vec2(float(i%3),float(i/3))-vec2(1.0);
        vec2 key = vec2(offset.x,residue(offset.y,21.0));
        float a = hashCell(ivec2(key));
        float b = hashCell(ivec2(key+vec2(37.0,71.0)));
        float c = hashCell(ivec2(key+vec2(17.0,13.0)));
        vec2 d = p-offset-vec2(0.27)-0.46*vec2(a,b);
        d.x += (b-0.5)*0.611*d.y;
        d.y *= 0.831+0.39*a;
        float radius = 0.251+0.341*c;
        float h = sqrt(max(0.0,radius*radius-dot(d,d)))*(0.431+0.621*a);
        h = max(0.0,min(h,0.719*radius+0.13*d.x)-0.097+0.051*grit);
        if (h>high) { high = h; color = b; }
    }
    return vec2(high,color);
}

vec4 draw(vec2 pixel) {
    vec2 xz = (pixel-vec2(512.0,0.0))/32.0;
    float wing = max(0.0,abs(pixel.x-512.0)-319.5);
    xz.x += sign(xz.x)*0.000875*wing*wing;
    float z = xz.y;
    float dx = xz.x-bendX(z);
    float x = abs(dx);
    float seed = 3.0*step(0.0,dx);
    float a = periodic(xz,1.0);
    float b = periodic(xz,3.0);
    float c = periodic(xz,9.0);
    float d = periodic(xz,23.0);
    float thicket = smoothstep(1.39,5.93,x);
    float earth = 0.033+0.019*b+0.099*a+0.041*c+0.027*d;
    earth += thicket*(0.831+1.071*a+0.48*b+0.211*c+0.187*d);
    float kerb = 1.341+0.049*(a-0.5)+0.03*(b-0.5);
    float w = abs(x-kerb);
    vec2 paving = vec2(dx*1.43,z*1.75);
    float row = floor(paving.y);
    float block = hashCell(ivec2(vec2(residue(row,42.0),1.0)));
    paving.x += block+0.11*b+0.18*fract(row*0.5);
    float id = hashCell(ivec2(vec2(floor(paving.x),residue(row,42.0))));
    vec2 gaps = abs(fract(paving)-vec2(0.5));
    float chipped = 0.041*(d-0.5)+0.02*(c-0.5);
    float joint = min(0.5-max(gaps.x,gaps.y),0.643-length(gaps))+chipped;
    float stone = smoothstep(0.001,0.065,joint);
    float grade = 0.006+0.019*a+0.021*b+0.009*c+0.014*d;
    float h = grade+stone*(0.031+0.016*id);
    float layer = 0.0;
    if (x>kerb-0.14) {
        float course = z*2.0+0.23*seed;
        float f = hashCell(ivec2(vec2(seed,residue(floor(course),48.0))));
        float rim = min(0.124-w,0.25-0.5*abs(fract(course)-0.5))+0.39*chipped;
        h = mix(max(0.048,earth*smoothstep(kerb-0.169,kerb+0.14,x)),0.221+0.037*f+0.019*c+0.008*d,smoothstep(-0.017,0.026,rim));
        layer = smoothstep(kerb+0.089,kerb+0.171,x);
        id = f;
        stone = 0.731+0.181*b;
    }
    if (abs(xz.x)>8.0) {
        float edge = smoothstep(8.0,10.37,abs(xz.x));
        vec2 rock = outcrop(xz,d);
        float grove = periodic(xz,0.25);
        float slope = 0.741+0.931*grove+0.481*a+0.231*b+0.093*c+0.047*d;
        float face = smoothstep(0.017,0.153,rock.x);
        h = mix(h,slope+rock.x,edge);
        layer = mix(layer,1.0-face,edge);
        id = mix(id,rock.y,edge*face);
        stone = mix(stone,0.619+0.317*c,edge*face);
    }
    return vec4(h,stone,layer,id);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
