// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    surf: f32,
    sheen: f32,
    twilight: f32,
    incandescence: f32,
    steam: f32,
    ejecta: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var surroundTex: texture_2d<f32>;

// Overlapping bounds keep every sample along the segment inside
// a known window, including intervals that straddle the repeat.
fn draw(pixel: vec2f) -> vec4f {
    var cell: vec2i = vec2i(pixel);
    var high: vec2f = vec2f(-2.0);
    var center: vec4f = textureLoad(surroundTex,cell,0);
    for (var j: i32 = -1; j<=1; j++) {
        var z: i32 = (cell.y+160+3*j)%160;
        for (var i: i32 = -1; i<=1; i++) {
            var index: vec2i = vec2i(clamp(cell.x+3*i,0,531),z);
            high = max(high,textureLoad(surroundTex,index,0).xy);
        }
    }
    return vec4f(high,center.xy);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
