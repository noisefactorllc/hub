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
uniform float lanterns;
uniform float twilight;
uniform float ripples;
uniform float mist;
uniform float windows;
uniform sampler2D worldTex;
in vec2 v_texCoord;
out vec4 fragColor;

vec4 draw(vec2 uv) {
    ivec2 size = ivec2(textureSize(worldTex,0));
    vec2 p = uv*vec2(size);
    // At half size the kernel centers land exactly on full-resolution texel boundaries.
    if (size.x % 2 == 0) { p.x = round(p.x); }
    if (size.y % 2 == 0) { p.y = round(p.y); }
    vec3 light = vec3(0.0);
    float weight = 0.0;
    for (int i = -2; i<=2; i++) {
        for (int j = -2; j<=2; j++) {
            vec2 d = vec2(float(i),float(j));
            ivec2 coord = clamp(ivec2(p+3.19*d),ivec2(0),size-ivec2(1));
            vec3 rgb = texelFetch(worldTex,coord,0).rgb;
            float w = exp(-0.221*dot(d,d));
            light += max(rgb-vec3(0.49),vec3(0.0))*w;
            weight += w;
        }
    }
    return vec4(light/weight,1.0);
}

void main() { fragColor = draw(v_texCoord); }
