#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;

uniform sampler2D worldTex;
uniform sampler2D glowTex;
uniform vec2 resolution;

in vec2 v_texCoord;
out vec4 fragColor;

vec3 acesTone(vec3 x) {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

void main() {
    vec2 px = 1.0 / max(resolution, vec2(1.0));
    vec3 col = texture(worldTex, v_texCoord).rgb;
    vec3 g0 = texture(glowTex, v_texCoord).rgb;
    vec3 g1 = texture(glowTex, clamp(v_texCoord + vec2(px.x * 6.0, px.y * 4.0), vec2(0.001), vec2(0.999))).rgb;
    vec3 g2 = texture(glowTex, clamp(v_texCoord - vec2(px.x * 6.0, px.y * 4.0), vec2(0.001), vec2(0.999))).rgb;
    vec3 g3 = texture(glowTex, clamp(v_texCoord + vec2(-px.x * 6.0, px.y * 4.0), vec2(0.001), vec2(0.999))).rgb;
    vec3 g4 = texture(glowTex, clamp(v_texCoord + vec2(px.x * 6.0, -px.y * 4.0), vec2(0.001), vec2(0.999))).rgb;
    vec3 glow = (g0 * 0.40 + (g1 + g2 + g3 + g4) * 0.15);

    col += glow * 0.22;
    col = acesTone(col * 1.08);
    col = pow(max(col, vec3(0.0)), vec3(1.0 / 2.2));
    fragColor = vec4(col, 1.0);
}
