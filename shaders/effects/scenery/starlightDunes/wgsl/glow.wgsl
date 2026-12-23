// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    milkyway: f32,
    stars: f32,
    airglow: f32,
    ripples: f32,
    moonlight: f32,
    _pad0: f32,
};

@group(0) @binding(0) var<uniform> uniforms : Uniforms;
@group(0) @binding(1) var worldSampler : sampler;
@group(0) @binding(2) var worldTex : texture_2d<f32>;

fn softKey(c : vec3f) -> vec3f {
    let l = dot(c, vec3f(0.2126, 0.7152, 0.0722));
    let w = smoothstep(0.90, 1.95, l);
    return c * w;
}

@fragment
fn main(@location(0) uvIn : vec2f) -> @location(0) vec4f {
    let uv = vec2f(uvIn.x, 1.0 - uvIn.y);
    let px = vec2f(1.0) / max(uniforms.resolution, vec2f(1.0));
    var acc = vec3f(0.0);
    acc += softKey(textureSample(worldTex, worldSampler, uv).rgb) * 0.24;
    acc += softKey(textureSample(worldTex, worldSampler, clamp(uv + vec2f(px.x * 2.5, 0.0), vec2f(0.001), vec2f(0.999))).rgb) * 0.13;
    acc += softKey(textureSample(worldTex, worldSampler, clamp(uv - vec2f(px.x * 2.5, 0.0), vec2f(0.001), vec2f(0.999))).rgb) * 0.13;
    acc += softKey(textureSample(worldTex, worldSampler, clamp(uv + vec2f(0.0, px.y * 2.5), vec2f(0.001), vec2f(0.999))).rgb) * 0.13;
    acc += softKey(textureSample(worldTex, worldSampler, clamp(uv - vec2f(0.0, px.y * 2.5), vec2f(0.001), vec2f(0.999))).rgb) * 0.13;
    acc += softKey(textureSample(worldTex, worldSampler, clamp(uv + vec2f(px.x * 4.5, px.y * 4.5), vec2f(0.001), vec2f(0.999))).rgb) * 0.06;
    acc += softKey(textureSample(worldTex, worldSampler, clamp(uv + vec2f(-px.x * 4.5, px.y * 4.5), vec2f(0.001), vec2f(0.999))).rgb) * 0.06;
    acc += softKey(textureSample(worldTex, worldSampler, clamp(uv + vec2f(px.x * 4.5, -px.y * 4.5), vec2f(0.001), vec2f(0.999))).rgb) * 0.06;
    acc += softKey(textureSample(worldTex, worldSampler, clamp(uv + vec2f(-px.x * 4.5, -px.y * 4.5), vec2f(0.001), vec2f(0.999))).rgb) * 0.06;
    return vec4f(acc, 1.0);
}
