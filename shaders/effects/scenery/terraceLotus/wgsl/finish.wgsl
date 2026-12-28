// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    glide: f32,
    altitude: f32,
    sunrise: f32,
    mist: f32,
    ripples: f32,
    foliage: f32,
    clouds: f32,
    shimmer: f32,
    _pad0: f32,
};

@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldSampler: sampler;
@group(0) @binding(2) var worldTex: texture_2d<f32>;
@group(0) @binding(3) var glowSampler: sampler;
@group(0) @binding(4) var glowTex: texture_2d<f32>;
@group(0) @binding(5) var<uniform> alpha: f32;
@group(0) @binding(6) var inputTex: texture_2d<f32>;

fn acesFilm(x: vec3f) -> vec3f {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3f(0.0), vec3f(1.0));
}

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

@fragment
fn main(@location(0) uvIn: vec2f, @builtin(position) position: vec4f) -> @location(0) vec4f {
    let uv = vec2f(uvIn.x, 1.0 - uvIn.y);
    let px = 1.0 / max(uniforms.resolution * 0.5, vec2f(1.0));
    var col = textureSample(worldTex, worldSampler, uv).rgb;
    let g0 = textureSample(glowTex, glowSampler, uv).rgb;
    let g1 = 0.25 * (
        textureSample(glowTex, glowSampler, clamp(uv + vec2f(px.x * 2.2, 0.0), vec2f(0.001), vec2f(0.999))).rgb +
        textureSample(glowTex, glowSampler, clamp(uv - vec2f(px.x * 2.2, 0.0), vec2f(0.001), vec2f(0.999))).rgb +
        textureSample(glowTex, glowSampler, clamp(uv + vec2f(0.0, px.y * 2.2), vec2f(0.001), vec2f(0.999))).rgb +
        textureSample(glowTex, glowSampler, clamp(uv - vec2f(0.0, px.y * 2.2), vec2f(0.001), vec2f(0.999))).rgb
    );
    col += (0.55 * g0 + 0.45 * g1) * mix(0.20, 0.36, clamp(uniforms.shimmer, 0.0, 1.0));
    col = acesFilm(col * 1.06);
    col = pow(max(col, vec3f(0.0)), vec3f(1.0 / 2.2));
    let luma = dot(col, vec3f(0.2126, 0.7152, 0.0722));
    let tint = mix(vec3f(0.96, 0.96, 1.04), vec3f(1.05, 0.98, 0.90), smoothstep(0.18, 0.80, luma));
    col = clamp(col * mix(vec3f(1.0), tint, 0.45 + 0.35 * clamp(uniforms.sunrise, 0.0, 1.0)), vec3f(0.0), vec3f(1.0));
    return nmCompositeAlpha(vec4f(col, 1.0), position.xy);
}
