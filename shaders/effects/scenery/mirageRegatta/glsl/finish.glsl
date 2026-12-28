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
uniform float wind;
uniform float spray;
uniform float daylight;
uniform float caustics;
uniform float breakers;
uniform float cloudsHigh;
uniform float focus;
uniform sampler2D worldTex;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}
vec3 expose(vec3 c) {
    vec3 light = max(c,vec3(0.0));
    float peak = max(light.r,max(light.g,light.b));
    float y = dot(light,vec3(0.24,0.68,0.08));
    float hot = smoothstep(1.2,6.0,y);
    vec3 x = mix(light,vec3(y),0.26*hot);
    vec3 film = x*(x+vec3(0.046))/(x*(x+vec3(0.25))+vec3(0.32));
    vec3 colorGain = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    return sqrt(mix(film,colorGain,0.22-0.17*hot));
}

vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 radiance = texelFetch(worldTex,pixel,0);
    vec3 sum = radiance.rgb;
    float glare = smoothstep(0.61,2.31,max(sum.r,max(sum.g,sum.b)));
    if (radiance.a < 11.0) {
        ivec2 hi = ivec2(textureSize(worldTex,0))-ivec2(1);
        float w = 0.39*focus*clamp(1.0-radiance.a*0.113,0.0,1.0);
        vec3 adjacent = texelFetch(worldTex,min(hi,pixel+ivec2(1,0)),0).rgb;
        adjacent += texelFetch(worldTex,min(hi,pixel+ivec2(0,1)),0).rgb;
        adjacent += texelFetch(worldTex,max(ivec2(0),pixel-ivec2(1,0)),0).rgb;
        adjacent += texelFetch(worldTex,max(ivec2(0),pixel-ivec2(0,1)),0).rgb;
        sum = mix(sum,0.25*adjacent,w*(1.0+0.31*glare));
    }
    float grain = (hashCell(ivec2(vec2(pixel)))-0.5)*0.009;
    return vec4(clamp(expose(sum*(0.184+0.576*daylight))+vec3(grain),vec3(0.0),vec3(1.0)),1.0);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() { fragColor = nmCompositeAlpha(draw(v_texCoord)); }
