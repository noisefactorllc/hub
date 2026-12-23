#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
uniform sampler2D worldTex;
uniform vec2 resolution;
uniform float sunbeams;
uniform float canopy;
in vec2 v_texCoord;
out vec4 fragColor;

vec3 softThresh(vec3 c, float th) {
    float l = max(c.r, max(c.g, c.b));
    return max(c - vec3(th * 0.72), vec3(0.0)) * smoothstep(th, th + 0.55, l);
}

void main() {
    vec2 uv = v_texCoord;
    vec2 px = 1.0 / max(resolution, vec2(1.0));
    float th = mix(0.92, 0.74, clamp(sunbeams, 0.0, 1.0));
    vec3 acc = vec3(0.0);
    float wSum = 0.0;
    for (int j = -2; j <= 2; j++) {
        for (int i = -2; i <= 2; i++) {
            vec2 off = vec2(float(i), float(j)) * px * 3.0;
            float w = exp(-0.22 * float(i * i + j * j));
            vec3 s = texture(worldTex, clamp(uv + off, vec2(0.001), vec2(0.999))).rgb;
            acc += softThresh(s, th) * w;
            wSum += w;
        }
    }
    vec3 glow = acc / max(wSum, 0.0001);
    vec3 tint = mix(vec3(1.04, 1.02, 0.84), vec3(1.00, 1.12, 0.76), clamp(canopy, 0.0, 1.0) * 0.45);
    fragColor = vec4(glow * tint, 1.0);
}
