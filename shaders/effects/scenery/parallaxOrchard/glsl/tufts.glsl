#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float sunset;
uniform float storm;
uniform float curl;
uniform float ferrous;
uniform float sway;
uniform float charge;
uniform float buoyancy;
uniform sampler2D sandTex;
uniform sampler2D peakTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sq(float a) { return a*a; }

float sweep() { return 6.28318530718*fract(time); }

vec4 relief(vec2 p) {
    vec2 q = fract(p/42.0+vec2(0.5,0.0))*768.0-vec2(0.5);
    vec2 f = fract(q);
    ivec2 a = (ivec2(floor(q))+ivec2(768))%ivec2(768);
    ivec2 b = (a+ivec2(1))%ivec2(768);
    return mix(mix(texelFetch(sandTex,a,0),texelFetch(sandTex,ivec2(b.x,a.y),0),f.x),
               mix(texelFetch(sandTex,ivec2(a.x,b.y),0),texelFetch(sandTex,b,0),f.x),f.y);
}

// Store each magnetic needle once in its own tile coordinates. A blade
// remains a world-space segment with a separate foot and moving tip.
vec4 draw(vec2 pixel) {
    ivec2 address = ivec2(floor(pixel));
    ivec2 index = ivec2(address.x/23,address.y%96);
    vec4 tuftCell = texelFetch(peakTex,index,0);
    if (tuftCell.y<0.049) { return vec4(0.0); }
    vec2 ij = vec2(index);
    float k = float(address.x%23);
    float h = hashCell(ivec2(ij+vec2(k,71.0)));
    float z = hashCell(ivec2(ij+vec2(34.0,k)));
    float w = hashCell(ivec2(ij+vec2(-k,131.0)));
    vec2 base = vec2(0.219)+(tuftCell.zw-vec2(4.0))*0.042;
    vec2 o = clamp(base+vec2(w-0.5,z-0.5)*0.227,vec2(0.029),vec2(0.398));
    if (address.y<96) {
        vec2 corner = 0.4375*ij+vec2(-20.97265625,0.02734375);
        float f = relief(corner+o).x-0.019;
        return vec4(o.x,f,o.y,h);
    }
    float lift = 0.5+0.5*cos(2.0*sweep()+6.28*hashCell(ivec2(ij)));
    float wind = 0.041+0.041*lift;
    float strength = smoothstep(0.049,0.43,tuftCell.y)*(0.31+0.69*ferrous);
    float amp = 0.151+0.351*strength;
    float len = amp*(0.147+0.853*sq(h))*(0.87+0.13*lift);
    vec2 dest = clamp(o+vec2((wind+(w-0.31)*0.19)*(0.19+h),0.24*(z-0.57)),vec2(0.021),vec2(0.416));
    return vec4(dest.x-o.x,len,dest.y-o.y,z);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
