// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    eruption: f32,
    wind: f32,
    charge: f32,
    river: f32,
    shimmer: f32,
    embers: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fountainTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var center: vec2f = (pixel-vec2f(32.0,28.0))/54.0;
    var mask: vec4f = vec4f(0.0);
    for (var j: i32 = 0; j<3; j++) {
        var bits: u32 = 0u;
        for (var k: i32 = 0; k<24; k++) {
            var pos: vec2f = textureLoad(fountainTex,vec2i(j*24+k,0),0).xy;
            var v: vec2f = pos-center;
            if (dot(v,v)<0.00692) { bits = bits | (1u << u32(k)); }
        }
        mask[j] = f32(bits);
    }
    return mask;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
