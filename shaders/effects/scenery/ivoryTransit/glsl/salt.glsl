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
uniform float sundial;
uniform float moon;
uniform float brine;
uniform float polish;
uniform float encounter;
uniform float exposureLevel;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}


// Closed drainage basins of salt. The lattice wraps on both axes
// so a track-length translation samples the same fault network.
vec2 fold(vec2 k,float period) {
    return k-period*floor(k/period);
}
float mineral(vec2 uv, float period) {
    vec2 p = uv*period;
    vec2 f = fract(p);
    vec2 c = floor(p);
    f = f*f*(vec2(3.0)-2.0*f);
    float a = hashCell(ivec2(fold(c,period)));
    float b = hashCell(ivec2(fold(c+vec2(1.0,0.0),period)));
    float d = hashCell(ivec2(fold(c+vec2(0.0,1.0),period)));
    float e = hashCell(ivec2(fold(c+vec2(1.0),period)));
    return mix(mix(a,b,f.x),mix(d,e,f.x),f.y);
}
vec4 draw(vec2 pixel) {
    vec2 q = (pixel-vec2(0.5))/576.0;
    vec2 uv = q+vec2(0.388,0.254);
    float warp = mineral(uv,24.0)-0.5;
    vec2 v = uv+vec2(0.021,-0.016)*warp;
    float coarse = mineral(v,9.0);
    float rim = mineral(v,32.0);
    float fine = mineral(v,121.0);
    float grit = mineral(v,281.0);
    float tide = 0.72*coarse+0.223*rim+0.087*fine+0.04*grit;
    float crest = smoothstep(0.627,0.691,tide);
    float step1 = smoothstep(0.704,0.741,tide);
    float step2 = smoothstep(0.797,0.816,tide);
    float crust = crest*(0.117+0.076*fine+0.04*grit)+0.061*step1+0.058*step2;
    return vec4(crust,tide,fine,grit);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
