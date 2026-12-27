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
uniform float fill;
uniform float pressure;
uniform float lamps;
uniform float weather;
uniform float focus;
uniform float motes;
uniform sampler2D stoneTex;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float tide() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float level() { return -0.291+0.761*fill+0.037*sin(2.0*tide()); }

vec4 stoneAt(vec2 texel) {
    vec2 p = clamp(texel,vec2(0.0),vec2(766.999));
    ivec2 i = ivec2(p);
    vec2 f = fract(p);
    vec4 low = mix(texelFetch(stoneTex,i,0),texelFetch(stoneTex,i+ivec2(1,0),0),f.x);
    vec4 high = mix(texelFetch(stoneTex,i+ivec2(0,1),0),texelFetch(stoneTex,i+ivec2(1,1),0),f.x);
    return mix(low,high,f.y);
}
vec4 mineral(vec2 q) {
    return stoneAt(abs(fract(q*0.179)*2.0-vec2(1.0))*767.0);
}

// Fractured courses share a relief field between direct and reflected
// rays. Water gathers along the same stone joints that support moss.
vec4 draw(vec2 pixel) {
    vec2 p = (floor(pixel)-vec2(28.0,81.0))/70.0;
    vec4 m = mineral(0.67*p);
    vec4 s = mineral(p*2.4+vec2(7.113));
    vec2 tile = p*vec2(0.809,1.646);
    tile.y += 0.053*(m.x-0.5)+0.047*(s.y-0.5);
    float row = floor(tile.y);
    tile.x *= 0.82+0.42*hashCell(ivec2(vec2(row,172.0)));
    tile.x += 0.473*row+0.151*sin(row*3.7)+0.13*sin(3.0*tile.x+1.793*row);
    vec2 blockId = floor(tile);
    float seed = hashCell(ivec2(blockId));
    float large = hashCell(ivec2(blockId+vec2(23.71,33.71)));
    vec2 gap = (vec2(0.5)-abs(fract(tile)-vec2(0.5)))*vec2(1.193,0.581);
    float wear = 0.054*(m.y-0.436)+0.017*(s.x-0.47)+0.012*s.z;
    float edge = min(gap.x,gap.y)-wear;
    float bevel = smoothstep(-0.008,0.053,edge);
    float mortar = smoothstep(-0.009,0.017,edge);
    float rain = mineral(p*vec2(0.741,0.157)+vec2(0.031*m.y)).z;
    float trickle = m.x*0.76+0.265*rain+0.166*s.x+0.083*large;
    float green = smoothstep(0.591,0.825,trickle+weather*0.067+0.216*(1.0-bevel)+0.041*sin(row));
    float pits = 0.011*(m.x-0.5)+0.011*(m.y-0.5)+0.008*(s.x-0.5);
    float depth = 0.011+0.019*(1.0-seed)+0.024*(1.0-bevel)+pits-0.021*green;
    return vec4(clamp(depth,0.001,0.061),mortar,green,seed);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
