// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    sway: f32,
    altitude: f32,
    lanterns: f32,
    sunbeams: f32,
    brass: f32,
    incense: f32,
    glaze: f32,
    _pad0: f32,
};

@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldSampler: sampler;
@group(0) @binding(2) var worldTex: texture_2d<f32>;
@group(0) @binding(3) var glowSampler: sampler;
@group(0) @binding(4) var glowTex: texture_2d<f32>;

fn acesFilm(x: vec3f) -> vec3f {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3f(0.0), vec3f(1.0));
}

@fragment
fn main(@location(0) uvIn: vec2f) -> @location(0) vec4f {
    let uv = vec2f(uvIn.x, 1.0 - uvIn.y);
    let px = 1.0 / max(uniforms.resolution * 0.5, vec2f(1.0));
    let edgeUV = 0.5 / vec2f(textureDimensions(glowTex,0));
    var col = textureSample(worldTex, worldSampler, uv).rgb;
    let g0 = textureSample(glowTex, glowSampler, clamp(uv,edgeUV,vec2f(1.0)-edgeUV)).rgb;
    let g1 = 0.25 * (
        textureSample(glowTex, glowSampler, clamp(uv + vec2f(px.x * 2.4, 0.0), edgeUV, vec2f(1.0)-edgeUV)).rgb +
        textureSample(glowTex, glowSampler, clamp(uv - vec2f(px.x * 2.4, 0.0), edgeUV, vec2f(1.0)-edgeUV)).rgb +
        textureSample(glowTex, glowSampler, clamp(uv + vec2f(0.0, px.y * 2.4), edgeUV, vec2f(1.0)-edgeUV)).rgb +
        textureSample(glowTex, glowSampler, clamp(uv - vec2f(0.0, px.y * 2.4), edgeUV, vec2f(1.0)-edgeUV)).rgb
    );
    col += (0.55 * g0 + 0.45 * g1) * mix(0.14, 0.24, clamp(max(uniforms.lanterns, uniforms.sunbeams), 0.0, 1.0));
    let p = uv - vec2f(0.5);
    let vig = clamp(1.0 - dot(p, p) * 0.36, 0.72, 1.0);
    col = acesFilm(col * 1.02 * vig);
    col = pow(max(col, vec3f(0.0)), vec3f(1.0 / 2.2));
    return vec4f(col, 1.0);
}
