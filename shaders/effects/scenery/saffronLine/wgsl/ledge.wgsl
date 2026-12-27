// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    curve: f32,
    snowline: f32,
    sunburst: f32,
    gold: f32,
    windage: f32,
    needles: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var cutTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var base: vec2i = vec2i(pixel)*4;
    var highest: f32 = -100.0;
    for (var k: i32 = 0; k < 25; k++) {
        var coord: vec2i = vec2i(min(639,base.x+k%5),(base.y+k/5)%768);
        highest = max(highest,textureLoad(cutTex,coord,0).x);
    }
    return vec4f(highest);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
