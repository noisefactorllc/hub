#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
uniform sampler2D worldTex;
uniform vec2 resolution;
uniform float alpenglow;
in vec2 v_texCoord;
out vec4 fragColor;

vec3 softThresh(vec3 c, float th) {
    float l = max(c.r, max(c.g, c.b));
    return max(c - vec3(th * 0.74), vec3(0.0)) * smoothstep(th, th + 0.48, l);
}

void main() {
    vec2 uv = v_texCoord;
    vec2 px = 1.0 / max(resolution, vec2(1.0));
    float th = mix(0.88, 0.68, clamp(alpenglow, 0.0, 1.0));
    vec3 acc = vec3(0.0);
    float wSum = 0.0;
    for (int j = -2; j <= 2; j++) {
        for (int i = -2; i <= 2; i++) {
            vec2 off = vec2(float(i), float(j)) * px * 2.8;
            float w = exp(-0.24 * float(i * i + j * j));
            vec3 s = texture(worldTex, clamp(uv + off, vec2(0.001), vec2(0.999))).rgb;
            acc += softThresh(s, th) * w;
            wSum += w;
        }
    }
    vec3 glow = acc / max(wSum, 0.0001);
    vec3 tint = mix(vec3(0.92, 0.96, 1.06), vec3(1.08, 0.94, 0.86), clamp(alpenglow, 0.0, 1.0));
    fragColor = vec4(glow * tint, 1.0);
}
