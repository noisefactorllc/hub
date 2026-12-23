#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float sway;
uniform float altitude;
uniform float sunbeam;
uniform float bounce;
uniform float strata;
uniform float dust;
uniform float shadows;
uniform sampler2D wallTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;
float sat(float x) { return clamp(x,0.0,1.0); }
float wrapMod(float x, float m) { return x-m*floor(x/m); }
float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2Z(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapMod(i.y,period);
    float y1 = wrapMod(i.y+1.0,period);
    return mix(mix(hashCell(ivec2(vec2(i.x,y0))),hashCell(ivec2(vec2(i.x+1.0,y0))),u.x),
               mix(hashCell(ivec2(vec2(i.x,y1))),hashCell(ivec2(vec2(i.x+1.0,y1))),u.x),u.y);
}


vec4 wallAt(vec2 uv) {
    vec2 size = vec2(textureSize(wallTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(wallTex,i,0),texelFetch(wallTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(wallTex,i+ivec2(0,1),0),texelFetch(wallTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec4 sides(float y, float z) {
    vec2 uv = vec2((y+0.75)*32.0+0.5,fract(z/PERIOD_Z)*1152.0+1.0);
    return wallAt(uv/vec2(352.0,1154.0));
}
vec2 slope() { return vec2(-0.191,0.11); }

// In sun coordinates each wall clips one side of a horizontal interval.
// The surviving interval casts the same moving edge on dust, fins and sand.
vec4 draw(vec2 pixel) {
    float y = (pixel.x-0.5)/12.0-0.5;
    float z = (pixel.y-1.0)/24.0;
    vec2 sw = slope();
    float lo = -7.0;
    float hi = 7.0;
    float indirect = 0.0;
    float narrow = 7.0;
    for (int i = 0; i<126; i++) {
        float h = y+0.043+0.081*float(i);
        if (h>8.37) { break; }
        vec2 range = sides(h,z+h*sw.y).xy-vec2(h*sw.x);
        lo = max(lo,range.x);
        hi = min(hi,range.y);
        narrow = min(narrow,range.y-range.x);
        indirect += sat(0.51+0.67*(hi-lo));
    }
    return vec4(lo,hi,indirect*0.0081,clamp(narrow,0.0,3.0));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
