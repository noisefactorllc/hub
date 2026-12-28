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
uniform float curtain;
uniform float braid;
uniform float power;
uniform float beacon;
uniform float ripples;
uniform float wind;
uniform float snow;
uniform float focus;
uniform sampler2D sceneTex;
uniform sampler2D glowTex;
uniform sampler2D veilTex;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}


vec4 halo(vec2 uv) {
    ivec2 dims = ivec2(textureSize(glowTex,0));
    vec2 q = uv*vec2(dims)-vec2(0.5);
    ivec2 base = ivec2(floor(q));
    vec2 t = fract(q);
    ivec2 hi = dims-ivec2(1);
    ivec2 i = clamp(base,ivec2(0),hi);
    ivec2 j = clamp(base+ivec2(1),ivec2(0),hi);
    return mix(mix(texelFetch(glowTex,i,0),texelFetch(glowTex,ivec2(j.x,i.y),0),t.x),
               mix(texelFetch(glowTex,ivec2(i.x,j.y),0),texelFetch(glowTex,j,0),t.x),t.y);
}

vec4 flare(vec2 uv) {
    ivec2 dims = ivec2(textureSize(veilTex,0));
    vec2 q = uv*vec2(dims)-vec2(0.5);
    ivec2 base = ivec2(floor(q));
    vec2 t = fract(q);
    ivec2 hi = dims-ivec2(1);
    ivec2 i = clamp(base,ivec2(0),hi);
    ivec2 j = clamp(base+ivec2(1),ivec2(0),hi);
    return mix(mix(texelFetch(veilTex,i,0),texelFetch(veilTex,ivec2(j.x,i.y),0),t.x),
               mix(texelFetch(veilTex,ivec2(i.x,j.y),0),texelFetch(veilTex,j,0),t.x),t.y);
}

vec4 draw(vec2 pixel) {
    vec2 uv = pixel/resolution;
    vec2 off = uv-vec2(0.5);
    vec3 direct = texelFetch(sceneTex,ivec2(pixel),0).rgb;
    vec3 spill = 0.44*halo(uv).rgb+flare(uv).rgb;
    float y = dot(direct,vec3(0.23,0.63,0.14));
    float haze = dot(spill,vec3(0.23,0.63,0.14));
    float isolate = y/(y+0.1+2.2*haze);
    vec3 light = direct*(0.95+0.29*isolate)+spill*0.331;
    light *= (1.0-0.66*dot(off,off))*vec3(1.0,0.97,1.06);
    float peak = max(light.r,max(light.g,light.b));
    vec3 film = light*(light+vec3(0.12))/(light*(light+vec3(0.57))+vec3(0.30));
    vec3 chroma = light*((peak+0.12)/(peak*(peak+0.57)+0.30));
    vec3 display = sqrt(mix(film,chroma,0.25));
    return vec4(clamp(display+vec3(0.009*(hashCell(ivec2(pixel))-0.5)),vec3(0.0),vec3(1.0)),1.0);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() { fragColor = nmCompositeAlpha(draw(gl_FragCoord.xy)); }
