// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    heave: f32,
    wash: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;

// Include the shared border so the bound encloses every bilinear cell.
fn draw(pixel: vec2f) -> vec4f {
    var base: vec2i = vec2i(pixel)*8;
    var peak: f32 = -7.0;
    var inner: f32 = -7.0;
    for (var i: i32 = 0; i<9; i++) {
        for (var j: i32 = 0; j<9; j++) {
            var cell: vec2i = min(base+vec2i(i,j),vec2i(1023));
            var h: f32 = textureLoad(landTex,cell,0).x;
            peak = max(peak,h);
            // The original easternmost tile ended one column early.
            if (cell.x<960) { inner = max(inner,h); }
        }
    }
    return vec4f(peak,inner,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
