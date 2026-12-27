// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    ochre: f32,
    torch: f32,
    karst: f32,
    skylight: f32,
    embers: f32,
    pools: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var ridgeTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var base: vec2i = vec2i(floor(pixel)*4.0);
    var peak: vec4f = vec4f(-9.0);
    for (var j: i32 = 0; j<4; j++) {
        for (var i: i32 = 0; i<4; i++) {
            peak = max(peak,textureLoad(ridgeTex,base+vec2i(i,j),0));
        }
    }
    return peak;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
