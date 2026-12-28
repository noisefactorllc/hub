#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform sampler2D worldTex;
uniform sampler2D glowTex;
uniform vec2 resolution;
uniform float aurora;
uniform float biolum;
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
    vec2 uv = v_texCoord;
    vec2 px = 1.0 / max(resolution * 0.5, vec2(1.0));
    vec2 size = vec2(textureSize(worldTex, 0));
    vec2 q = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 a = ivec2(q);
    vec2 f = fract(q);
    vec3 lo = mix(texelFetch(worldTex,a,0).rgb,texelFetch(worldTex,a+ivec2(1,0),0).rgb,f.x);
    vec3 hi = mix(texelFetch(worldTex,a+ivec2(0,1),0).rgb,texelFetch(worldTex,a+ivec2(1),0).rgb,f.x);
    vec3 col = mix(lo,hi,f.y);
    vec3 g0 = texture(glowTex, uv).rgb;
    vec3 g1 = 0.25 * (
        texture(glowTex, clamp(uv + vec2(px.x * 2.4, 0.0), vec2(0.001), vec2(0.999))).rgb +
        texture(glowTex, clamp(uv - vec2(px.x * 2.4, 0.0), vec2(0.001), vec2(0.999))).rgb +
        texture(glowTex, clamp(uv + vec2(0.0, px.y * 2.4), vec2(0.001), vec2(0.999))).rgb +
        texture(glowTex, clamp(uv - vec2(0.0, px.y * 2.4), vec2(0.001), vec2(0.999))).rgb
    );
    col += (0.55 * g0 + 0.45 * g1) * mix(0.24, 0.44, clamp(max(aurora, biolum), 0.0, 1.0));
    col = acesFilm(col * 1.08);
    col = pow(max(col, vec3(0.0)), vec3(1.0 / 2.2));
    float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
    vec3 tint = mix(vec3(0.92, 0.98, 1.06), vec3(0.96, 1.04, 1.02), smoothstep(0.18, 0.80, luma));
    col = clamp(col * mix(vec3(1.0), tint, 0.45 + 0.30 * clamp(aurora, 0.0, 1.0)), 0.0, 1.0);
    fragColor = nmCompositeAlpha(vec4(col, 1.0));
}
