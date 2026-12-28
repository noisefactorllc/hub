#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
uniform sampler2D worldTex;
uniform sampler2D glowTex;
uniform vec2 resolution;
uniform float sunbeams;
uniform float tannin;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

vec3 sampleBilinear(highp sampler2D tex, vec2 uv) {
    vec2 dims = vec2(textureSize(tex, 0));
    vec2 q = clamp(uv * dims - vec2(0.5), vec2(0.0), dims - vec2(1.001));
    ivec2 lo = ivec2(q);
    vec2 f = fract(q);
    vec3 c00 = texelFetch(tex, lo, 0).rgb;
    vec3 c10 = texelFetch(tex, lo + ivec2(1, 0), 0).rgb;
    vec3 c01 = texelFetch(tex, lo + ivec2(0, 1), 0).rgb;
    vec3 c11 = texelFetch(tex, lo + ivec2(1, 1), 0).rgb;
    return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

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
    vec2 uv = v_texCoord;
    vec2 px = 1.0 / max(resolution * 0.5, vec2(1.0));
    vec3 col = sampleBilinear(worldTex, uv);
    vec3 g0 = sampleBilinear(glowTex, uv);
    vec3 g1 = 0.25 * (
        sampleBilinear(glowTex, clamp(uv + vec2(px.x * 2.4, 0.0), vec2(0.001), vec2(0.999))) +
        sampleBilinear(glowTex, clamp(uv - vec2(px.x * 2.4, 0.0), vec2(0.001), vec2(0.999))) +
        sampleBilinear(glowTex, clamp(uv + vec2(0.0, px.y * 2.4), vec2(0.001), vec2(0.999))) +
        sampleBilinear(glowTex, clamp(uv - vec2(0.0, px.y * 2.4), vec2(0.001), vec2(0.999)))
    );
    col += (0.55 * g0 + 0.45 * g1) * mix(0.18, 0.30, clamp(sunbeams, 0.0, 1.0));
    col = acesFilm(col * 0.96);
    col = pow(max(col, vec3(0.0)), vec3(1.0 / 2.2));
    float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
    vec3 tint = mix(vec3(0.96, 0.95, 0.90), vec3(0.99, 0.97, 0.86), smoothstep(0.18, 0.80, luma));
    col = clamp(col * mix(vec3(1.0), tint, 0.35 + 0.35 * clamp(tannin, 0.0, 1.0)), 0.0, 1.0);
    fragColor = nmCompositeAlpha(vec4(col, 1.0));
}
