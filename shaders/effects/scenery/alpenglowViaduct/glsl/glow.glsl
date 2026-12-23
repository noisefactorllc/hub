#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;

uniform sampler2D worldTex;
uniform vec2 resolution;
uniform float alpenglow;
uniform float lamps;

in vec2 v_texCoord;
out vec4 fragColor;

vec3 softThresh(vec3 c, float th) {
    float l = max(c.r, max(c.g, c.b));
    return max(c - vec3(th * 0.74), vec3(0.0)) * smoothstep(th, th + 0.55, l);
}

void main() {
    vec2 uv = v_texCoord;
    vec2 px = 1.0 / max(resolution, vec2(1.0));
    float th = mix(1.04, 0.84, clamp(max(alpenglow, lamps), 0.0, 1.0));
    vec3 acc = vec3(0.0);
    float wSum = 0.0;
    for (int j = -2; j <= 2; j++) {
        for (int i = -2; i <= 2; i++) {
            float fi = float(i);
            float fj = float(j);
            vec2 off = vec2(fi, fj) * px * 3.0;
            float w = exp(-0.22 * (fi * fi + fj * fj));
            vec3 s = texture(worldTex, clamp(uv + off, vec2(0.001), vec2(0.999))).rgb;
            acc += softThresh(s, th) * w;
            wSum += w;
        }
    }
    vec3 glow = acc / max(wSum, 0.0001);
    vec3 tint = mix(vec3(1.06, 0.88, 0.82), vec3(1.14, 0.84, 0.62), clamp(lamps, 0.0, 1.0) * 0.55);
    fragColor = vec4(glow * tint, 1.0);
}
