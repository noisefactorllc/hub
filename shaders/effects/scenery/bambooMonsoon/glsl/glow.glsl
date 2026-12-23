#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float rain;
uniform float lanterns;
uniform float mist;
uniform float wind;
uniform float focus;
uniform sampler2D worldTex;
in vec2 v_texCoord;
out vec4 fragColor;

vec3 pickGlow(vec3 c) {
    float l = dot(c, vec3(0.24, 0.68, 0.08));
    float w = smoothstep(0.65, 1.95, l);
    return max(c, vec3(0.0)) * w;
}

vec4 draw(vec2 uv) {
    ivec2 dims = textureSize(worldTex, 0);
    vec3 acc = vec3(0.0);
    float wSum = 0.0;
    for (int dy = -2; dy <= 2; dy++) {
        for (int dx = -2; dx <= 2; dx++) {
            float w = exp(-0.22 * float(dx * dx + dy * dy));
            vec2 suv = clamp(uv + vec2(float(dx), float(dy)) * 3.0 / vec2(dims), vec2(0.001), vec2(0.999));
            ivec2 p = clamp(ivec2(suv * vec2(dims)), ivec2(0), dims - ivec2(1));
            acc += pickGlow(texelFetch(worldTex, p, 0).rgb) * w;
            wSum += w;
        }
    }
    return vec4(acc / max(0.001, wSum), 1.0);
}

void main() { fragColor = draw(v_texCoord); }
