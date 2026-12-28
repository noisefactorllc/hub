#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float sunlight;
uniform float sunAngle;
uniform float cypress;
uniform float patina;
uniform float warmth;
uniform sampler2D worldTex;
uniform sampler2D glowTex;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

vec3 sampleGlowBilinear(vec2 uv) {
    ivec2 dims = ivec2(textureSize(glowTex, 0));
    vec2 fDims = vec2(dims);
    vec2 p = uv * fDims - vec2(0.5);
    ivec2 i0 = clamp(ivec2(floor(p)), ivec2(0), dims - ivec2(1));
    ivec2 i1 = clamp(ivec2(floor(p)) + ivec2(1), ivec2(0), dims - ivec2(1));
    vec2 f = fract(p);
    vec3 c00 = texelFetch(glowTex, i0, 0).rgb;
    vec3 c10 = texelFetch(glowTex, ivec2(i1.x, i0.y), 0).rgb;
    vec3 c01 = texelFetch(glowTex, ivec2(i0.x, i1.y), 0).rgb;
    vec3 c11 = texelFetch(glowTex, i1, 0).rgb;
    return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

vec3 acesTone(vec3 x) {
    return clamp((x * (2.51 * x + vec3(0.03))) / (x * (2.43 * x + vec3(0.59)) + vec3(0.14)), vec3(0.0), vec3(1.0));
}

vec4 draw(vec2 pixel) {
    vec2 uv = pixel/resolution;
    vec2 px = vec2(1.0) / max(resolution, vec2(1.0));
    vec3 col = texelFetch(worldTex,ivec2(pixel),0).rgb;
    vec3 g0 = sampleGlowBilinear(uv);
    vec3 g1 = sampleGlowBilinear(uv + vec2(px.x * 6.0, px.y * 4.0));
    vec3 g2 = sampleGlowBilinear(uv - vec2(px.x * 6.0, px.y * 4.0));
    vec3 g3 = sampleGlowBilinear(uv + vec2(-px.x * 6.0, px.y * 4.0));
    vec3 g4 = sampleGlowBilinear(uv + vec2(px.x * 6.0, -px.y * 4.0));
    vec3 glow = (g0 * 0.40 + (g1 + g2 + g3 + g4) * 0.15);

    col += glow * 0.20;
    col = acesTone(col * 0.59);
    col = pow(max(col, vec3(0.0)), vec3(1.0 / 2.2));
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
