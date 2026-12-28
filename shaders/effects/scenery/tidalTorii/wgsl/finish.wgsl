// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    tide: f32,
    dusk: f32,
    lanterns: f32,
    mist: f32,
    ripple: f32,
    weathering: f32,
    drift: f32,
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
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3f(0.0), vec3f(1.0));
}

fn draw(pixel: vec2f) -> vec4f {
    let uv = pixel / max(uniforms.resolution, vec2f(1.0));
    let px = 1.0 / max(uniforms.resolution * 0.5, vec2f(1.0));

    var col = textureSample(worldTex, worldSampler, uv).rgb;
    let g0 = textureSample(glowTex, glowSampler, uv).rgb;
    let g1 = 0.25 * (
        textureSample(glowTex, glowSampler, clamp(uv + vec2f(px.x * 2.4, 0.0), vec2f(0.001), vec2f(0.999))).rgb +
        textureSample(glowTex, glowSampler, clamp(uv - vec2f(px.x * 2.4, 0.0), vec2f(0.001), vec2f(0.999))).rgb +
        textureSample(glowTex, glowSampler, clamp(uv + vec2f(0.0, px.y * 2.4), vec2f(0.001), vec2f(0.999))).rgb +
        textureSample(glowTex, glowSampler, clamp(uv - vec2f(0.0, px.y * 2.4), vec2f(0.001), vec2f(0.999))).rgb
    );
    let glow = 0.55 * g0 + 0.45 * g1;
    let gAmt = mix(0.24, 0.44, clamp(uniforms.lanterns, 0.0, 1.0));
    col += glow * gAmt;

    col = acesFilm(col * 1.06);
    col = pow(max(col, vec3f(0.0)), vec3f(1.0 / 2.2));
    let luma = dot(col, vec3f(0.2126, 0.7152, 0.0722));
    let gradeTint = mix(vec3f(0.97, 0.98, 1.03), vec3f(1.03, 0.99, 0.95), smoothstep(0.22, 0.78, luma));
    col = clamp(col * mix(vec3f(1.0), gradeTint, 0.5 + 0.35 * clamp(uniforms.dusk, 0.0, 1.0)), vec3f(0.0), vec3f(1.0));
    return vec4f(col, 1.0);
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
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return nmCompositeAlpha(draw(pos.xy), pos.xy); }
