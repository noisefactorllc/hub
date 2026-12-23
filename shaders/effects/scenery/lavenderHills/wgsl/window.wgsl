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
@group(0) @binding(1) var stemsTex: texture_2d<f32>;

// Pack adjacent stalk heights for a sliding window test. Read contiguous
// groups before gathering the visible roots in depth order.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2i = vec2i(pixel);
    return vec4f(textureLoad(stemsTex,p,0).x,
                textureLoad(stemsTex,vec2i(min(767,p.x+1),p.y),0).x,
                textureLoad(stemsTex,vec2i(min(767,p.x+2),p.y),0).x,
                textureLoad(stemsTex,vec2i(min(767,p.x+3),p.y),0).x);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
