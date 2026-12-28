// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    aurora: f32,
    biolum: f32,
    snow: f32,
    ripples: f32,
    stars: f32,
    _pad0: f32,
};

@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var glowSampler: sampler;
@group(0) @binding(3) var glowTex: texture_2d<f32>;
@group(0) @binding(4) var<uniform> alpha: f32;
@group(0) @binding(5) var inputTex: texture_2d<f32>;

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
    let size = vec2f(textureDimensions(worldTex, 0));
    let q = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    let a = vec2i(q);
    let f = fract(q);
    let lo = mix(textureLoad(worldTex,a,0).rgb,textureLoad(worldTex,a+vec2i(1,0),0).rgb,f.x);
    let hi = mix(textureLoad(worldTex,a+vec2i(0,1),0).rgb,textureLoad(worldTex,a+vec2i(1),0).rgb,f.x);
    var col = mix(lo,hi,f.y);
    let g0 = textureSample(glowTex, glowSampler, uv).rgb;
    let g1 = 0.25 * (
        textureSample(glowTex, glowSampler, clamp(uv + vec2f(px.x * 2.4, 0.0), vec2f(0.001), vec2f(0.999))).rgb +
        textureSample(glowTex, glowSampler, clamp(uv - vec2f(px.x * 2.4, 0.0), vec2f(0.001), vec2f(0.999))).rgb +
        textureSample(glowTex, glowSampler, clamp(uv + vec2f(0.0, px.y * 2.4), vec2f(0.001), vec2f(0.999))).rgb +
        textureSample(glowTex, glowSampler, clamp(uv - vec2f(0.0, px.y * 2.4), vec2f(0.001), vec2f(0.999))).rgb
    );
    col += (0.55 * g0 + 0.45 * g1) * mix(0.24, 0.44, clamp(max(uniforms.aurora, uniforms.biolum), 0.0, 1.0));
    col = acesFilm(col * 1.08);
    col = pow(max(col, vec3f(0.0)), vec3f(1.0 / 2.2));
    let luma = dot(col, vec3f(0.2126, 0.7152, 0.0722));
    let tint = mix(vec3f(0.92, 0.98, 1.06), vec3f(0.96, 1.04, 1.02), smoothstep(0.18, 0.80, luma));
    col = clamp(col * mix(vec3f(1.0), tint, 0.45 + 0.30 * clamp(uniforms.aurora, 0.0, 1.0)), vec3f(0.0), vec3f(1.0));
    return nmCompositeAlpha(vec4f(col, 1.0), position.xy);
}
