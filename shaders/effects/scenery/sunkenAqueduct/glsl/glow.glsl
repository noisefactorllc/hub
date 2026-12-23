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
uniform float sunlight;
uniform float ripples;
uniform float mist;
uniform float motes;
uniform float focus;
uniform sampler2D worldTex;
in vec2 v_texCoord;
out vec4 fragColor;

vec4 draw(vec2 uv) {
    ivec2 dims = ivec2(textureSize(worldTex, 0));
    ivec2 hi = dims - ivec2(1);
    vec2 center = uv * vec2(dims);
    vec3 sum = vec3(0.0);
    float wSum = 0.0;
    float scale = float(dims.y) / 720.0;

    for (int i = 0; i < 16; i++) {
        float fi = float(i);
        float a = fi * 2.3999632;
        float rad = (1.6 + 1.65 * sqrt(fi)) * scale * 2.3;
        ivec2 tap = clamp(ivec2(round(center + vec2(cos(a), sin(a)) * rad)), ivec2(0), hi);
        vec3 c = texelFetch(worldTex, tap, 0).rgb;
        float lum = max(c.r, max(c.g, c.b));
        float soft = smoothstep(0.75, 2.3, lum);
        float w = 1.0 / (1.0 + 0.14 * fi);
        sum += c * soft * w;
        wSum += w;
    }
    return vec4(sum / max(0.001, wSum), 1.0);
}

void main() { fragColor = draw(v_texCoord); }
