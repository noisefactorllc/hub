// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    lavender: f32,
    sunlight: f32,
    breeze: f32,
    haze: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var start: vec2i = vec2i(pixel)*6-vec2i(1);
    var high: f32 = -9.0;
    for (var j: i32 = 0; j<8; j++) {
        for (var i: i32 = 0; i<8; i++) {
            var p: vec2i = clamp(start+vec2i(i,j),vec2i(0),vec2i(1151,767));
            high = max(high,textureLoad(landTex,p,0).x);
        }
    }
    return vec4f(high,0.0,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
