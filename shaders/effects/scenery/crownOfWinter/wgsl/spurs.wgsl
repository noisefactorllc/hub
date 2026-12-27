// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    curtain: f32,
    braid: f32,
    power: f32,
    beacon: f32,
    ripples: f32,
    wind: f32,
    snow: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;

// Bounds enclose the endpoints of every linear segment in the column.
fn crest(x: i32, z: i32) -> f32 {
    var lo: vec2f = vec2f(textureLoad(landTex,vec2i(x,z),0).x,textureLoad(landTex,vec2i(x,z+1),0).x);
    var hi: vec2f = vec2f(textureLoad(landTex,vec2i(x,z+2),0).x,textureLoad(landTex,vec2i(x,z+3),0).x);
    var peak: vec2f = max(lo,hi);
    return max(peak.x,peak.y);
}

fn draw(pixel: vec2f) -> vec4f {
    var x: i32 = i32(pixel.x);
    var row: i32 = i32(pixel.y)*16;
    return vec4f(crest(x,row),crest(x,row+4),crest(x,row+8),crest(x,row+12));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
