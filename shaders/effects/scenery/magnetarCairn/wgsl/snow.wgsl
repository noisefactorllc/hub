// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    umbra: f32,
    storm: f32,
    corona: f32,
    current: f32,
    flux: f32,
    lift: f32,
    mercury: f32,
    roughness: f32,
    dustfall: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var rangeTex: texture_2d<f32>;

// Front-to-back skyline bounds for fast interval rejection.
fn draw(pixel: vec2f) -> vec4f {
    var cell: vec2i = vec2i(pixel);
    var high: f32 = -9.0;
    var envelope: vec4f = vec4f(0.0);
    for (var j: i32 = 0; j<4; j++) {
        for (var i: i32 = 0; i<4; i++) {
            high = max(high,textureLoad(rangeTex,vec2i(cell.x,cell.y*16+4*j+i),0).x);
        }
        envelope[j] = high;
    }
    return envelope;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
