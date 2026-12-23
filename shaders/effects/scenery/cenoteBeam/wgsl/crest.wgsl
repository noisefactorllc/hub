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
@group(0) @binding(1) var waveTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var p: vec2i = vec2i(pixel);
    return vec4f(textureLoad(waveTex,p,0).x,textureLoad(waveTex,p+vec2i(1,0),0).x,
                textureLoad(waveTex,p+vec2i(0,1),0).x,textureLoad(waveTex,p+vec2i(1),0).x);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
