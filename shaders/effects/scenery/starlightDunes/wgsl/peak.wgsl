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
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var base: vec2i = vec2i(pixel)*8;
    var high: vec2f = vec2f(-4.0);
    for (var y: i32 = 0; y<=8; y++) {
        for (var x: i32 = 0; x<=8; x++) {
            var j: vec2i = vec2i(min(base.x+x,511),(base.y+y)%384);
            var h: vec2f = textureLoad(landTex,j,0).xy;
            high = max(high,h);
        }
    }
    return vec4f(high,0.0,0.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
