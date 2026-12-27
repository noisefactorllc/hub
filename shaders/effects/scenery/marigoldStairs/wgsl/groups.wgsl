// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    turquoise: f32,
    sunlight: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var binsTex: texture_2d<f32>;

// Each bit names a nonempty rig group in this real or reflected tile.
fn draw(pixel: vec2f) -> vec4f {
    var cell: vec2i = vec2i(pixel);
    var groups: u32 = 0u;
    for (var j: i32 = 0; j<21; j++) {
        var words: vec4f = textureLoad(binsTex,cell+vec2i(j*56,0),0);
        if (dot(words,vec4f(1.0))>0.5) { groups = groups | (1u<<u32(j)); }
    }
    return vec4f(f32(groups),0.0,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
