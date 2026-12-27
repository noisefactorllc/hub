// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    spray: f32,
    daylight: f32,
    caustics: f32,
    breakers: f32,
    cloudsHigh: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var seaTex: texture_2d<f32>;

// A bilinear patch has no interior maximum above its corner heights.
// Bound each block both with and without the near breaking crest.
fn draw(pixel: vec2f) -> vec4f {
    var origin: vec2i = vec2i(pixel)*8;
    var high: vec2f = vec2f(-1.0);
    for (var j: i32 = 0; j<=8; j++) {
        for (var i: i32 = 0; i<=8; i++) {
            var at: vec2i = (origin+vec2i(i,j))%vec2i(768,512);
            var h: vec4f = textureLoad(seaTex,at,0);
            high = max(high,vec2f(h.x,h.x+0.271*h.w));
        }
    }
    return vec4f(high,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
