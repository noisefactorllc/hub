#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;

precision highp int;
precision highp sampler2D;
uniform sampler2D worldTex;
uniform sampler2D glowTex;
uniform vec2 resolution;
uniform float sunbeams;
uniform float clarity;

in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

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

vec3 acesFilm(vec3 x) {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}


vec3 resolveWorld(vec2 uv) {
    vec2 dims = vec2(textureSize(worldTex,0));
    vec2 p = clamp(uv*dims-vec2(0.5),vec2(0.0),dims-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec2 w = mix(f,f*f*(vec2(3.0)-2.0*f),0.48);
    vec3 lo = mix(texelFetch(worldTex,a,0).rgb,texelFetch(worldTex,a+ivec2(1,0),0).rgb,w.x);
    vec3 hi = mix(texelFetch(worldTex,a+ivec2(0,1),0).rgb,texelFetch(worldTex,a+ivec2(1),0).rgb,w.x);
    return mix(lo,hi,w.y);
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
    vec3 col = resolveWorld(uv);
    vec3 g0 = texture(glowTex, uv).rgb;
    vec3 g1 = 0.25 * (
        texture(glowTex, clamp(uv + vec2(px.x * 2.4, 0.0), vec2(0.001), vec2(0.999))).rgb +
        texture(glowTex, clamp(uv - vec2(px.x * 2.4, 0.0), vec2(0.001), vec2(0.999))).rgb +
        texture(glowTex, clamp(uv + vec2(0.0, px.y * 2.4), vec2(0.001), vec2(0.999))).rgb +
        texture(glowTex, clamp(uv - vec2(0.0, px.y * 2.4), vec2(0.001), vec2(0.999))).rgb
    );
    col += (0.55 * g0 + 0.45 * g1) * mix(0.16, 0.30, clamp(sunbeams, 0.0, 1.0));
    float peak = max(col.r, max(col.g, col.b));
    float excess = max(0.0, peak - 0.508);
    col *= (0.508 + excess / (1.0 + 2.57 * excess)) / max(peak, 0.508);
    col = acesFilm(col * 1.04);
    col = pow(max(col, vec3(0.0)), vec3(1.0 / 2.2));
    float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
    vec3 tint = mix(vec3(0.92, 1.00, 1.06), vec3(1.02, 1.03, 0.98), smoothstep(0.20, 0.82, luma));
    col = clamp(col * mix(vec3(1.0), tint, 0.25 + 0.30 * clamp(clarity, 0.0, 1.0)), 0.0, 1.0);
    if (nmExtendedColor) { col = nmP3ToWorking(col); }
    fragColor = nmCompositeAlpha(vec4(col, 1.0));
}
