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
@group(0) @binding(1) var basinTex: texture_2d<f32>;

// Maximum projected elevation over each depth interval, including
// the interpolation margin across adjacent azimuth columns.
fn draw(pixel: vec2f) -> vec4f {
    var x: i32 = i32(pixel.x);
    var row: i32 = i32(pixel.y)*16;
    var crest: vec4f = vec4f(-100.0);
    for (var j: i32 = 0; j<4; j++) {
        for (var i: i32 = 0; i<4; i++) {
            var y: f32 = textureLoad(basinTex,vec2i(x,row+4*j+i),0).x;
            crest[j] = max(crest[j],y);
        }
    }
    return crest;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
