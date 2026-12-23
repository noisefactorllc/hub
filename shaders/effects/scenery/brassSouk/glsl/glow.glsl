#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;

uniform sampler2D worldTex;
uniform vec2 resolution;
uniform float lanterns;
uniform float sunbeams;

in vec2 v_texCoord;
out vec4 fragColor;

vec3 softThresh(vec3 c, float th) {
    float l = max(c.r, max(c.g, c.b));
    return max(c - vec3(th * 0.72), vec3(0.0)) * smoothstep(th, th + 0.55, l);
}

void main() {
    vec2 px = 1.0 / max(resolution, vec2(1.0));
    vec2 edgeUV = 0.5 / vec2(textureSize(worldTex,0));
    float th = mix(1.06, 0.86, clamp(max(lanterns, sunbeams), 0.0, 1.0));
    vec3 acc = vec3(0.0);
    float wSum = 0.0;
    for (int j = -2; j <= 2; j++) {
        for (int i = -2; i <= 2; i++) {
            float fi = float(i);
            float fj = float(j);
            vec2 off = vec2(fi, fj) * px * 3.0;
            float w = exp(-0.22 * (fi * fi + fj * fj));
            vec3 s = texture(worldTex, clamp(v_texCoord + off, edgeUV, vec2(1.0)-edgeUV)).rgb;
            acc += softThresh(s, th) * w;
            wSum += w;
        }
    }
    vec3 glow = acc / max(wSum, 0.0001);
    fragColor = vec4(glow * vec3(1.10, 0.94, 0.72), 1.0);
}
