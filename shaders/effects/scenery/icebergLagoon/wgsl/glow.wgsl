// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution : vec2f,
    time : f32,
    travel : f32,
    drift : f32,
    altitude : f32,
    icebergs : f32,
    glacierBlue : f32,
    ripples : f32,
    twilight : f32,
    warmth : f32,
    _pad : f32,
};

@group(0) @binding(0) var<uniform> uniforms : Uniforms;
@group(0) @binding(1) var worldSampler : sampler;
@group(0) @binding(2) var worldTex : texture_2d<f32>;

fn softKey(c : vec3f, th : f32) -> vec3f {
    let l = max(c.r, max(c.g, c.b));
    return max(c - vec3f(th * 0.78), vec3f(0.0)) * smoothstep(th, th + 0.55, l);
}

@fragment
fn main(@location(0) uvIn : vec2f) -> @location(0) vec4f {
    let uv = vec2f(uvIn.x, 1.0 - uvIn.y);
    let px = 1.0 / max(uniforms.resolution, vec2f(1.0));
    let th = mix(0.95, 0.78, clamp(uniforms.twilight, 0.0, 1.0));
    var acc = softKey(textureSample(worldTex, worldSampler, uv).rgb, th) * 0.28;
    acc += softKey(textureSample(worldTex, worldSampler, clamp(uv + vec2f(px.x * 2.5, 0.0), vec2f(0.001), vec2f(0.999))).rgb, th) * 0.13;
    acc += softKey(textureSample(worldTex, worldSampler, clamp(uv - vec2f(px.x * 2.5, 0.0), vec2f(0.001), vec2f(0.999))).rgb, th) * 0.13;
    acc += softKey(textureSample(worldTex, worldSampler, clamp(uv + vec2f(0.0, px.y * 2.5), vec2f(0.001), vec2f(0.999))).rgb, th) * 0.13;
    acc += softKey(textureSample(worldTex, worldSampler, clamp(uv - vec2f(0.0, px.y * 2.5), vec2f(0.001), vec2f(0.999))).rgb, th) * 0.13;
    acc += softKey(textureSample(worldTex, worldSampler, clamp(uv + vec2f(px.x * 4.5, px.y * 4.5), vec2f(0.001), vec2f(0.999))).rgb, th) * 0.05;
    acc += softKey(textureSample(worldTex, worldSampler, clamp(uv + vec2f(-px.x * 4.5, px.y * 4.5), vec2f(0.001), vec2f(0.999))).rgb, th) * 0.05;
    acc += softKey(textureSample(worldTex, worldSampler, clamp(uv + vec2f(px.x * 4.5, -px.y * 4.5), vec2f(0.001), vec2f(0.999))).rgb, th) * 0.05;
    acc += softKey(textureSample(worldTex, worldSampler, clamp(uv + vec2f(-px.x * 4.5, -px.y * 4.5), vec2f(0.001), vec2f(0.999))).rgb, th) * 0.05;
    return vec4f(acc, 1.0);
}
