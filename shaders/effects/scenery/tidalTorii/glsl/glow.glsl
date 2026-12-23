#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;

uniform sampler2D worldTex;
uniform vec2 resolution;
uniform float lanterns;
uniform float dusk;

out vec4 fragColor;

vec3 softThreshold(vec3 c, float thresh) {
    float l = dot(c, vec3(0.31, 0.57, 0.12));
    float w = smoothstep(thresh, thresh + 0.55, l);
    return max(c - vec3(thresh * 0.69), vec3(0.0)) * (w * 0.43);
}

vec4 draw(vec2 pixel) {
    vec2 uv = pixel / max(resolution * 0.5, vec2(1.0));
    vec2 px = 1.0 / max(resolution, vec2(1.0));
    float thresh = mix(0.79, 0.61, clamp(lanterns, 0.0, 1.0));

    vec3 acc = vec3(0.0);
    float wSum = 0.0;
    for (int j = -2; j <= 2; j++) {
        for (int i = -2; i <= 2; i++) {
            vec2 off = vec2(float(i), float(j)) * px * 3.2;
            float w = exp(-0.22 * (float(i * i + j * j)));
            vec3 s = texture(worldTex, clamp(uv + off, vec2(0.001), vec2(0.999))).rgb;
            acc += softThreshold(s, thresh) * w;
            wSum += w;
        }
    }
    vec3 glow = acc / max(wSum, 0.0001);
    vec3 tint = mix(vec3(1.04, 0.96, 0.88), vec3(1.10, 0.94, 0.82), clamp(dusk, 0.0, 1.0));
    return vec4(glow * tint, 1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
