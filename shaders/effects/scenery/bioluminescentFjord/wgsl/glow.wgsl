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
@group(0) @binding(1) var worldSampler: sampler;
@group(0) @binding(2) var worldTex: texture_2d<f32>;

fn softThresh(c: vec3f, th: f32) -> vec3f {
    let l = max(c.r, max(c.g, c.b));
    return max(c - vec3f(th * 0.72), vec3f(0.0)) * smoothstep(th, th + 0.55, l);
}

@fragment
fn main(@location(0) uvIn: vec2f) -> @location(0) vec4f {
    let uv = vec2f(uvIn.x, 1.0 - uvIn.y);
    let px = 1.0 / max(uniforms.resolution, vec2f(1.0));
    let th = mix(0.86, 0.68, clamp(max(uniforms.aurora, uniforms.biolum), 0.0, 1.0));
    var acc = vec3f(0.0);
    var wSum = 0.0;
    for (var j: i32 = -2; j <= 2; j = j + 1) {
        for (var i: i32 = -2; i <= 2; i = i + 1) {
            let fi = f32(i);
            let fj = f32(j);
            let off = vec2f(fi, fj) * px * 3.2;
            let w = exp(-0.22 * (fi * fi + fj * fj));
            let s = textureSample(worldTex, worldSampler, clamp(uv + off, vec2f(0.001), vec2f(0.999))).rgb;
            acc += softThresh(s, th) * w;
            wSum += w;
        }
    }
    let glow = acc / max(wSum, 0.0001);
    let tint = mix(vec3f(0.82, 1.08, 1.05), vec3f(0.88, 1.02, 1.14), clamp(uniforms.biolum, 0.0, 1.0) * 0.5);
    return vec4f(glow * tint, 1.0);
}
