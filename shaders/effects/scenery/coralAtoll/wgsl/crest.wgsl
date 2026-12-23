// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    caustics: f32,
    coral: f32,
    clarity: f32,
    surface: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var bedTex: texture_2d<f32>;

// The extra border contains the full support of the bilinear bed.
fn draw(pixel: vec2f) -> vec4f {
    var start: vec2i = vec2i(pixel)*12;
    var peak: f32 = -1.0;
    for (var y: i32 = 0; y<14; y++) {
        for (var x: i32 = 0; x<14; x++) {
            var index: vec2i = vec2i(clamp(start.x+x-1,0,575),start.y+y);
            peak = max(peak,textureLoad(bedTex,index,0).x);
        }
    }
    return vec4f(peak,0.0,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
