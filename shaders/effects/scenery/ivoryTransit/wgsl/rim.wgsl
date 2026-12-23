// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sundial: f32,
    moon: f32,
    brine: f32,
    polish: f32,
    encounter: f32,
    exposureLevel: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var chalkTex: texture_2d<f32>;

// Consecutive blocks overlap at their common vertex. Linear
// interpolation of adjacent maxima bounds every interpolated height.
fn draw(pixel: vec2f) -> vec4f {
    var i: i32 = i32(pixel.x);
    var j: i32 = i32(pixel.y)*32;
    var tops: vec4f = vec4f(-100.0);
    var h: f32 = textureLoad(chalkTex,vec2i(i,j),0).x;
    for (var k: i32 = 0; k < 4; k++) {
        var peak: f32 = h;
        for (var m: i32 = 1; m <= 8; m++) {
            h = textureLoad(chalkTex,vec2i(i,j+8*k+m),0).x;
            peak = max(peak,h);
        }
        tops[k] = peak;
    }
    return tops;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
