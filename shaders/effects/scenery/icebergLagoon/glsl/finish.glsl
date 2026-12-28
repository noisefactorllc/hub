#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;

const bool nmExtendedColor = false;

// Linear Display P3 to linear sRGB (D65).
vec3 nmP3Linear(vec3 c) {
    return vec3(dot(c.rg, vec2(1.22493995, -0.224940095)),
                dot(c.rg, vec2(-0.042056822, 1.04205693)),
                dot(c, vec3(-0.019637657, -0.078635984, 1.09827363)));
}

// Keep the authored primaries through the optics, then return signed, encoded sRGB.
vec3 nmP3ToWorking(vec3 c) {
    vec3 m = abs(c);
    vec3 decoded = sign(c) * mix(pow((m + vec3(0.055)) / 1.055, vec3(2.4)), m / 12.92, lessThanEqual(m, vec3(0.04045)));
    vec3 rgb = nmP3Linear(decoded);
    m = abs(rgb);
    return sign(rgb) * mix(1.055 * pow(m, vec3(1.0 / 2.4)) - vec3(0.055), m * 12.92, lessThanEqual(m, vec3(0.0031308)));
}

uniform vec2 resolution;
uniform float twilight;
uniform float warmth;
uniform sampler2D worldTex;
uniform sampler2D glowTex;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

vec3 sampleBilinear(highp sampler2D tex, vec2 uv) {
    vec2 dims = vec2(textureSize(tex, 0));
    vec2 q = clamp(uv * dims - vec2(0.5), vec2(0.0), dims - vec2(1.0));
    ivec2 lo = ivec2(q);
    ivec2 hi = min(lo + ivec2(1), ivec2(dims) - ivec2(1));
    vec2 f = fract(q);
    vec3 c00 = texelFetch(tex, lo, 0).rgb;
    vec3 c10 = texelFetch(tex, ivec2(hi.x, lo.y), 0).rgb;
    vec3 c01 = texelFetch(tex, ivec2(lo.x, hi.y), 0).rgb;
    vec3 c11 = texelFetch(tex, ivec2(hi.x, hi.y), 0).rgb;
    return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

vec3 acesTone(vec3 x) {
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
    vec2 px = 1.0 / max(resolution, vec2(1.0));
    vec3 col = sampleBilinear(worldTex, uv);
    vec3 g0 = sampleBilinear(glowTex, uv);
    vec3 g1 = sampleBilinear(glowTex, clamp(uv + vec2(px.x * 5.0, px.y * 3.5), vec2(0.001), vec2(0.999)));
    vec3 g2 = sampleBilinear(glowTex, clamp(uv - vec2(px.x * 5.0, px.y * 3.5), vec2(0.001), vec2(0.999)));
    vec3 g3 = sampleBilinear(glowTex, clamp(uv + vec2(-px.x * 5.0, px.y * 3.5), vec2(0.001), vec2(0.999)));
    vec3 g4 = sampleBilinear(glowTex, clamp(uv + vec2(px.x * 5.0, -px.y * 3.5), vec2(0.001), vec2(0.999)));
    vec3 glow = g0 * 0.40 + (g1 + g2 + g3 + g4) * 0.15;

    col += glow * mix(0.14, 0.28, clamp(twilight, 0.0, 1.0));
    float w = clamp(warmth, 0.0, 1.0);
    col *= vec3(mix(0.92, 1.08, w), mix(0.97, 1.01, w), mix(1.08, 0.90, w));
    float peak = max(col.r, max(col.g, col.b));
    float excess = max(0.0, peak - 0.619);
    col *= (0.619 + excess / (1.0 + 1.617 * excess)) / max(peak, 0.619);
    col = acesTone(col * 0.96);
    col = pow(max(col, vec3(0.0)), vec3(1.0 / 2.2));
    if (nmExtendedColor) { fragColor = nmCompositeAlpha(vec4(nmP3ToWorking(col), 1.0)); return; }
    fragColor = nmCompositeAlpha(vec4(col, 1.0));
}
