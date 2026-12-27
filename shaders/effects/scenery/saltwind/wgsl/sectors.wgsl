// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunlight: f32,
    flowers: f32,
    wind: f32,
    clouds: f32,
    chop: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var sprigBinsTex: texture_2d<f32>;

// One bit per group of sprigs, in the same order as depth testing.
// Camera and sunlight bins are independent rows of the same surface.
fn draw(pixel: vec2f) -> vec4f {
    var tile: vec2i = vec2i(pixel);
    var low: u32 = 0u;
    var high: u32 = 0u;
    for (var g: i32 = 0; g<41; g++) {
        var words: vec4f = textureLoad(sprigBinsTex,tile+vec2i(g*64,0),0);
        if (dot(words,vec4f(1.0))<0.5) { continue; }
        if (g<17) { low |= 1u<<u32(g); }
        else { high |= 1u<<u32(g-17); }
    }
    return vec4f(f32(low),f32(high),0.0,0.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
