#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float drift;
uniform float altitude;
uniform float sunbeam;
uniform float clarity;
uniform float caustics;
uniform float ripples;
uniform float foliage;
uniform float mist;
uniform sampler2D worldTex;
in vec2 v_texCoord;
out vec4 fragColor;

vec3 softThresh(vec3 c, float th) {
    float l = max(c.r, max(c.g, c.b));
    return max(c - vec3(th * 0.72), vec3(0.0)) * smoothstep(th, th + 0.55, l);
}

vec4 worldAt(vec2 uv) {
    vec2 size = vec2(textureSize(worldTex,0));
    vec2 p = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(worldTex,i,0),texelFetch(worldTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(worldTex,i+ivec2(0,1),0),texelFetch(worldTex,i+ivec2(1,1),0),f.x);
    return mix(a,b,f.y);
}
vec4 draw(vec2 uv) {
    vec2 px = 1.0 / max(resolution, vec2(1.0));
    float th = mix(0.92, 0.74, clamp(sunbeam, 0.0, 1.0));
    vec3 acc = vec3(0.0);
    float wSum = 0.0;
    for (int j = -2; j <= 2; j++) {
        for (int i = -2; i <= 2; i++) {
            vec2 off = vec2(float(i), float(j)) * px * 3.2;
            float w = exp(-0.22 * float(i * i + j * j));
            vec3 s = worldAt(uv+off).rgb;
            acc += softThresh(s, th) * w;
            wSum += w;
        }
    }
    vec3 glow = acc / max(wSum, 0.0001);
    vec3 tint = mix(vec3(0.86, 1.04, 1.02), vec3(0.96, 1.08, 0.96), clamp(caustics, 0.0, 1.0) * 0.45);
    return vec4(glow * tint, 1.0);
}

void main() { fragColor = draw(v_texCoord); }
