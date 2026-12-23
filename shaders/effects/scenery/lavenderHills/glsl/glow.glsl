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
uniform float lavender;
uniform float sunlight;
uniform float breeze;
uniform float haze;
uniform float warmth;
uniform sampler2D worldTex;
in vec2 v_texCoord;
out vec4 fragColor;

vec3 softKey(vec3 c, float th) {
    float l = max(c.r, max(c.g, c.b));
    return max(c - vec3(th * 0.78), vec3(0.0)) * smoothstep(th, th + 0.55, l);
}
vec4 draw(vec2 uv) {
    ivec2 size = ivec2(textureSize(worldTex,0));
    ivec2 pos = ivec2(uv*vec2(size));
    float threshold = 0.913-0.171*sunlight;
    vec3 light = vec3(0.0);
    for (int i = 0; i<9; i++) {
        ivec2 p = pos+ivec2(i%3-1,i/3-1)*3;
        light += softKey(texelFetch(worldTex,clamp(p,ivec2(0),size-ivec2(1)),0).rgb,threshold);
    }
    return vec4(light/9.0,1.0);
}

void main() { fragColor = draw(v_texCoord); }
