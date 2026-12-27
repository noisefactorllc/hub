// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    revolve: f32,
    tide: f32,
    basalt: f32,
    rain: f32,
    patina: f32,
    ember: f32,
    storm: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var bedTex: texture_2d<f32>;

// Include the shared border so the bound encloses every bilinear cell.
fn draw(pixel: vec2f) -> vec4f {
    var base: vec2i = vec2i(pixel)*8;
    var peak: f32 = -7.0;
    for (var i: i32 = 0; i<9; i++) {
        for (var j: i32 = 0; j<9; j++) {
            var cell: vec2i = min(base+vec2i(i,j),vec2i(1023,1407));
            peak = max(peak,textureLoad(bedTex,cell,0).x);
        }
    }
    return vec4f(peak,0.0,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
