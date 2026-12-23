// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    rift: f32,
    sunHeight: f32,
    dust: f32,
    wind: f32,
    ash: f32,
    unfold: f32,
    upheaval: f32,
    particles: f32,
    focus: f32,
    aperture: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldTex: texture_2d<f32>;

fn draw(px: vec2f) -> vec4f {
    var base: vec2i = vec2i(px)*8;
    var hi: f32 = -100.0;
    for (var i: i32 = 0; i <= 8; i++) {
        for (var j: i32 = 0; j <= 8; j++) {
            hi = max(hi,textureLoad(fieldTex,min(base+vec2i(i,j),vec2i(767)),0).x);
        }
    }
    return vec4f(hi);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
