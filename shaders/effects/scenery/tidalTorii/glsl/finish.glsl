#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;

uniform sampler2D worldTex;
uniform sampler2D glowTex;
uniform vec2 resolution;
uniform float lanterns;
uniform float dusk;

uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

vec3 acesFilm(vec3 x) {
    float a = 2.51;
    float b = 0.03;
    float c = 2.43;
    float d = 0.59;
    float e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

vec4 draw(vec2 pixel) {
    vec2 uv = pixel / max(resolution, vec2(1.0));
    vec2 px = 1.0 / max(resolution * 0.5, vec2(1.0));

    vec3 col = texture(worldTex, uv).rgb;
    vec3 g0 = texture(glowTex, uv).rgb;
    vec3 g1 = 0.25 * (
        texture(glowTex, clamp(uv + vec2(px.x * 2.4, 0.0), vec2(0.001), vec2(0.999))).rgb +
        texture(glowTex, clamp(uv - vec2(px.x * 2.4, 0.0), vec2(0.001), vec2(0.999))).rgb +
        texture(glowTex, clamp(uv + vec2(0.0, px.y * 2.4), vec2(0.001), vec2(0.999))).rgb +
        texture(glowTex, clamp(uv - vec2(0.0, px.y * 2.4), vec2(0.001), vec2(0.999))).rgb
    );
    vec3 glow = 0.55 * g0 + 0.45 * g1;
    float gAmt = mix(0.24, 0.44, clamp(lanterns, 0.0, 1.0));
    col += glow * gAmt;

    // Gentle twilight film grade
    col = acesFilm(col * 1.06);
    col = pow(max(col, vec3(0.0)), vec3(1.0 / 2.2));
    // Subtle twilight shadow coolness & warm highlights
    float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
    vec3 gradeTint = mix(vec3(0.97, 0.98, 1.03), vec3(1.03, 0.99, 0.95), smoothstep(0.22, 0.78, luma));
    col = clamp(col * mix(vec3(1.0), gradeTint, 0.5 + 0.35 * clamp(dusk, 0.0, 1.0)), 0.0, 1.0);
    return vec4(col, 1.0);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() { fragColor = nmCompositeAlpha(draw(gl_FragCoord.xy)); }
