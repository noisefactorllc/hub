#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;

uniform sampler2D worldTex;
uniform sampler2D glowTex;
uniform vec2 resolution;
uniform float lanterns;
uniform float sunbeams;

in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

vec3 acesFilm(vec3 x) {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() {
    vec2 px = 1.0 / max(resolution * 0.5, vec2(1.0));
    vec2 edgeUV = 0.5 / vec2(textureSize(glowTex,0));
    vec3 col = texture(worldTex, v_texCoord).rgb;
    vec3 g0 = texture(glowTex, clamp(v_texCoord,edgeUV,vec2(1.0)-edgeUV)).rgb;
    vec3 g1 = 0.25 * (
        texture(glowTex, clamp(v_texCoord + vec2(px.x * 2.4, 0.0), edgeUV, vec2(1.0)-edgeUV)).rgb +
        texture(glowTex, clamp(v_texCoord - vec2(px.x * 2.4, 0.0), edgeUV, vec2(1.0)-edgeUV)).rgb +
        texture(glowTex, clamp(v_texCoord + vec2(0.0, px.y * 2.4), edgeUV, vec2(1.0)-edgeUV)).rgb +
        texture(glowTex, clamp(v_texCoord - vec2(0.0, px.y * 2.4), edgeUV, vec2(1.0)-edgeUV)).rgb
    );
    col += (0.55 * g0 + 0.45 * g1) * mix(0.14, 0.24, clamp(max(lanterns, sunbeams), 0.0, 1.0));
    vec2 p = v_texCoord - vec2(0.5);
    float vig = clamp(1.0 - dot(p, p) * 0.36, 0.72, 1.0);
    col = acesFilm(col * 1.02 * vig);
    col = pow(max(col, vec3(0.0)), vec3(1.0 / 2.2));
    fragColor = nmCompositeAlpha(vec4(col, 1.0));
}
