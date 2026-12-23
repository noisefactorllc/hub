// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    drift: f32,
    altitude: f32,
    sunbeam: f32,
    clarity: f32,
    caustics: f32,
    ripples: f32,
    foliage: f32,
    mist: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var summitTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var origin: vec2i = vec2i(floor(pixel))*4;
    var top: f32 = -100.0;
    for (var y: i32 = 0; y<4; y++) {
        for (var x: i32 = 0; x<4; x++) {
            top = max(top,textureLoad(summitTex,origin+vec2i(x,y),0).x);
        }
    }
    return vec4f(top,0.0,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
