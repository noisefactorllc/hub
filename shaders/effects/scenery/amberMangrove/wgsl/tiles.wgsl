// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    canopy: f32,
    ripples: f32,
    mist: f32,
    tannin: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var spanTex: texture_2d<f32>;

// Match the group ordering in the ray walk. Each lane stores a
// lossless set of candidate branches in the shared tile surface.
fn draw(pixel: vec2f) -> vec4f {
    var x: i32 = i32(pixel.x);
    var y: i32 = i32(pixel.y);
    var groupRow: i32 = x/72+18*(y/48);
    var column: vec4f = textureLoad(spanTex,vec2i(x%72,groupRow),0);
    var row: vec4f = textureLoad(spanTex,vec2i(72+y%48,groupRow),0);
    var bits: vec4f = vec4f(0.0);
    for (var i: i32 = 0; i<4; i++) {
        bits[i] = f32(u32(column[i]) & u32(row[i]));
    }
    return bits;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
