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
    suspension: f32,
    striation: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var wallsTex: texture_2d<f32>;

// Bilinear cells never leave their corner bounds. Store the innermost
// reach of each wall so an open interval needs no detailed test.
fn draw(pixel: vec2f) -> vec4f {
    var start: vec2i = vec2i(pixel)*8;
    var a: f32 = -100.0;
    var b: f32 = 100.0;
    for (var j: i32 = 0; j<9; j++) {
        for (var i: i32 = 0; i<9; i++) {
            var v: vec2f = textureLoad(wallsTex,start+vec2i(i,j),0).xy;
            a = max(a,v.x);
            b = min(b,v.y);
        }
    }
    return vec4f(a,b,0.0,0.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
